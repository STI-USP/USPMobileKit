# USPOIDCKit e host OIDC para iOS 15+

Produto experimental do [pacote principal](../../Package.swift) para homologação. O produto USPAuthKit continua usando OAuth1. O host iOS deve vincular USPOIDCKit, importar USPOIDCKit e manter uma instância de USPAuthClient por configuração no MainActor. Para a API Swift de baixo nível, use Pilot diretamente como nos exemplos abaixo. Configure o redirect no app e no client público do realm. Use issuer e URL base da API de teste HTTPS definidos pela equipe, sem valores vindos de links externos.

```swift
let pilot = try Pilot(issuer: issuer, client: clientID, redirect: redirectURL, api: readOnlyEndpoint)
if !pilot.hasLocalSession {
    try await pilot.login(from: presenter)
}
let response = try await pilot.read()
// Ao sair, aguarde o resultado antes de iniciar outro login.
try await pilot.revokeAndLogout()
```

Em nova abertura, o inicializador tenta restaurar a sessão. A propriedade `hasLocalSession` indica somente a presença de estado local. A API pode exigir renovação. A [política de restauração](../../docs/iterations/15-secure-session/walkthrough.md) descreve migração e recuperação de falhas. Encaminhe o retorno externo para pilot.resume(url) quando o navegador exigir. Para sair apenas no dispositivo, use `try pilot.logoutLocally()`. A saída com revogação tenta invalidar o refresh token sem abrir o navegador para encerrar o SSO. Consulte os [resultados de revogação e a política de expiração](../../docs/iterations/16-token-lifecycle/walkthrough.md). Não use em produção.

## Login e saída compartilhada

O login padrão permite aproveitar a sessão do navegador. Para solicitar nova autenticação quando o piloto estiver sem sessão local, use `try await pilot.login(from: presenter, policy: .reauthenticate)`. A opção envia prompt=login ao provedor.

Escolha uma ação de saída por vez. Use `logoutLocally()` para limpeza no aparelho, `revokeAndLogout()` para tentar também desativar o dispositivo configurado e revogar o refresh token, ou a operação abaixo quando o usuário escolher explicitamente encerrar a sessão compartilhada. Ela já inclui a saída do aplicativo.

```swift
let result = try await pilot.logoutIncludingSSO(
    from: presenter,
    postLogoutRedirect: registeredLogoutURL
)
let appOutcome = result.application
let browserOutcome = result.browser
```

Use uma URL de retorno fixa da variante, cadastrada no Keycloak e no app, com caminho e sem query ou fragmento. Encaminhe o retorno externo para `pilot.resume(url)`. O resultado .returned indica um callback correlacionado. Não garante saída imediata dos outros aplicativos. Cancelar o navegador não restaura a sessão local. Não registre o pedido de logout ou sua URL em logs. Consulte a [matriz de resultados e homologação](../../docs/iterations/20-logout-sso/walkthrough.md).

## Perfil institucional

Este pacote referencia o produto USPAuthKit da raiz por caminho relativo. Mantenha a estrutura do repositório ao adicionar o pacote local. No MainActor, após login ou restauração, leia o perfil da sessão atual.

```swift
let identity = try pilot.identity()
let displayName = identity.user.nomeUsuario
let number = identity.numeroUSP
let affiliations = identity.user.vinculos
```

Os nomes padrão `numeroUSP` e `vinculos` são exemplos provisórios. Para outra configuração use `pilot.identity(mapping: ProfileClaims(number: "numero_usp", affiliations: "vinculo"))`. Para pedir scopes adicionais no login interativo, use `try await pilot.login(from: presenter, additionalScopes: ["email", "usp-perfil"])` somente se o client os oferecer. O login original pede openid e profile. A restauração não solicita novos scopes.

Se uma renovação não trouxer ID token, `identity()` lança `IdentityError.missingIDToken`. O acesso à API continua independente do perfil. Descarte cópias locais ao sair ou mudar de conta. Não registre o perfil em logs nem use os vínculos para autorizar operações. Veja [mapeamento e limites](../../docs/iterations/18-identity-resolution/walkthrough.md).

## Chamadas autenticadas

Com uma URL base de API sem query, passe segmentos de caminho sem codificação prévia. Este exemplo usa uma rota ilustrativa.

```swift
let page = try await pilot.send(
    .get,
    path: ["avisos"],
    query: [URLQueryItem(name: "pagina", value: "1")]
)
let data = page.data
let status = page.status
```

Use `.post(json:)`, `.put(json:)` ou `.patch(json:)` com Data produzido por JSONEncoder. Para excluir, use `.delete`. O app deve escolher rotas confiáveis da audiência configurada e manter credenciais e dados sensíveis fora da URL. A URL base integra a chave de persistência. Mudá-la seleciona outra sessão local.

Apenas GET pode ser repetido uma vez após 401. O coordenador não reenvia escritas. Em caso de falha, confirme o resultado no backend antes de decidir se cabe uma nova operação. Consulte o [contrato de erros e limites](../../docs/iterations/17-authenticated-networking/walkthrough.md).

## Registro opcional de dispositivos

Para o piloto com push, use o inicializador abaixo desde a abertura do app, inclusive na restauração. A URL base deve estar livre de query. O exemplo pressupõe que o app fornece a versão, a identificação da aplicação e uma função para solicitar a exclusão do token no Firebase.

```swift
let devices = DeviceConfiguration(app: appID, version: appVersion) {
    solicitarExclusaoDoTokenFCM()
}
let pilot = try Pilot(issuer: issuer, client: clientID, redirect: redirectURL,
                      api: apiBaseURL, devices: devices)
if !pilot.hasLocalSession {
    try await pilot.login(from: presenter)
}
// Separar falha de push de falha de autenticação.
try await pilot.registerDevice(fcmToken: tokenAtual)
```

O aplicativo deve obter o token atual depois da autenticação ou restauração e chamar registerDevice novamente quando o Firebase entregar outro token. Se o token chegar antes da sessão, consultar o valor atual após o login. Repetir explicitamente em caso de erro transitório. A biblioteca não importa Firebase e não grava o token FCM.

Para desvincular a instalação antes de revogar, aguarde `try await pilot.revokeAndLogout()`. A saída local não desativa a instalação no servidor. O callback de remoção só notifica o app. O app deve acompanhar a conclusão da exclusão no Firebase antes de iniciar outra conta. Evite capturar o piloto fortemente no callback. Veja o [contrato experimental e os limites de homologação](../../docs/iterations/19-device-registration/walkthrough.md).

## Seleção de autenticação no host

O XcodeGen injeta `USP_AUTH_MODE` em `USPAuthMode` no Info.plist. A variante padrão `oidc` lê Pilot.local.json. Sem configuração válida o acesso permanece bloqueado. Para verificar a composição legada, acrescente `USP_AUTH_MODE=oauth1` ao comando xcodebuild do [roteiro](../../docs/iterations/22-oidc-migration/ecard.md). O host cria USPAuthService com UserDefaults isolado e exibe o modo escolhido. Essa variante não inicia login real, lê configuração OIDC ou registra push. A seleção é fixa durante a execução.

## Piloto e-Card USP

O [guia de migração](../../docs/integration/oidc-migration.md) descreve a preparação dos consumidores. O [roteiro do e-Card](../../docs/iterations/22-oidc-migration/ecard.md) contém os redirects atuais, a configuração local, a ponte Objective-C e a verificação com os headers do app. A tela do host exige uma leitura protegida e número USP explícito. Não emite cartões. Sem Pilot.local.json, não inicia login.

O adapter Swift do Cardápio permanece como referência de compatibilidade da iteração 21. O host ativo usa USPAuthClient do USPOIDCKit.

## Verificação

Na raiz do repositório, execute `swift test --filter USPOIDCKitTests` para os testes de sessão no macOS. Na mesma raiz, execute o esquema USPMobileKit-Package com `-only-testing:USPOIDCKitTests` em um simulador iOS para incluir AppAuth. Para o Keychain, execute o teste hospedado descrito no walkthrough. Veja [evidências e limitações](../../docs/iterations/14-oidc-spike/walkthrough.md).

A versão fixada do [AppAuth](https://github.com/openid/AppAuth-iOS/tree/3.1.0) usa licença Apache 2.0. A biblioteca cuida de discovery, PKCE, troca do código e validade dos tokens. A sessão coordena os chamadores, a persistência e a tentativa adicional de leitura.

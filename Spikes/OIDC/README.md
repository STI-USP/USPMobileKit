# Spike OIDC para iOS 15+

Pacote SwiftPM isolado para homologação. O produto USPAuthKit continua usando OAuth1. O host iOS deve adicionar este pacote local, importar OIDCSpike e manter uma instância de Pilot por configuração, no MainActor. Configure o redirect no app e no client público do realm. Use issuer e URL base da API de teste HTTPS definidos pela equipe, sem valores vindos de links externos.

```swift
let pilot = try Pilot(issuer: issuer, client: clientID, redirect: redirectURL, api: readOnlyEndpoint)
if !pilot.hasLocalSession {
    try await pilot.login(from: presenter)
}
let response = try await pilot.read()
// Ao sair, aguarde o resultado antes de iniciar outro login.
try await pilot.revokeAndLogout()
```

Em nova abertura, o inicializador tenta restaurar a sessão. A propriedade `hasLocalSession` indica somente a presença de estado local. A API pode exigir renovação. A [política de restauração](../../docs/iterations/15-secure-session/walkthrough.md) descreve migração e recuperação de falhas. Encaminhe o retorno externo para pilot.resume(url) quando o navegador exigir. Para sair apenas no dispositivo, use `try pilot.logoutLocally()`. A saída com revogação tenta invalidar o refresh token, preservando o SSO do navegador. Consulte os [resultados de revogação e a política de expiração](../../docs/iterations/16-token-lifecycle/walkthrough.md). Não use em produção.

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

## Verificação

Na raiz do repositório, execute `swift test --package-path Spikes/OIDC` para os testes de sessão no macOS. No diretório deste pacote, execute o esquema OIDCSpike em um simulador iOS para incluir AppAuth. Para o Keychain, execute o teste hospedado descrito no walkthrough. Veja [evidências e limitações](../../docs/iterations/14-oidc-spike/walkthrough.md).

A versão fixada do [AppAuth](https://github.com/openid/AppAuth-iOS/tree/3.1.0) usa licença Apache 2.0. A biblioteca cuida de discovery, PKCE, troca do código e validade dos tokens. A sessão coordena os chamadores, a persistência e a tentativa adicional de leitura.

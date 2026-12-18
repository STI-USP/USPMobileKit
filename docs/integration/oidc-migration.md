# Migrar um aplicativo iOS de OAuth1 para OIDC

**O e-Card USP é o piloto confirmado.** Comece pelo [roteiro do host e-Card](../iterations/22-oidc-migration/ecard.md). A primeira meta é demonstrar login, acesso a um GET protegido e identidade com número USP. A emissão e apresentação de cartões continuam dependentes da API da carteira.

O produto publicado USPAuthKit permanece em OAuth1. USPOIDCKit é um produto experimental para homologação em iOS 15 ou superior. Não existe versão publicada com essa integração. O guia descreve a adoção gradual pelos demais apps, condicionada à homologação do piloto. Para continuar no fluxo atual, consulte a [migração de legado](legacy-migration.md).

## 1. Levantar o contrato por app

Preencha uma [ficha de adoção](oidc-app-checklist.md) por aplicativo e ambiente. Não inclua tokens, dados pessoais ou segredos. Separe o que é necessário ao login do que é exigido por cada API.

| Frente | Evidência necessária antes de habilitar |
|---|---|
| Keycloak | Issuer HTTPS, discovery, client público, PKCE S256, redirects exatos de login e saída e escopos aprovados. Confirmar claims do ID token, rotação, prazos e SSO em [STI-244](https://linear.app/sti-mobile/issue/STI-244) |
| Backend | API da audiência esperada, GET protegido sem efeitos colaterais, rejeição de token ausente ou de outra audiência, códigos de erro e dispositivos em [STI-245](https://linear.app/sti-mobile/issue/STI-245) |
| App | Variante, versão mínima, composição única, cenas, dados offline, foto, notificações e chamadas fora do SDK. Mapear método, host, caminho, credencial, regra de repetição e dono de cada rota |

Pesquise os pontos de acoplamento também em Objective-C, tarefas em background e extensões.

```sh
rg -n 'USPAuthService|wsuserid|currentWSUserId|userData|oauthToken|startWithToken|updateNotificationToken|isLoggedIn|loginInWebView' -g '*.swift' -g '*.m' -g '*.h'
```

## 2. Isolar a variante de homologação

- Use Swift tools 6.1 e iOS 15+. No Xcode, selecione a branch `feature/oidc` de `https://github.com/STI-USP/USPMobileKit.git` ou um checkout local da [raiz](../../Package.swift). Adicione o produto `USPOIDCKit` ao target de homologação. Para migrar do spike, remova a referência local a Spikes/OIDC e troque `import OIDCSpike` por `import USPOIDCKit`. O manifesto fixa AppAuth 3.1.0. Vincule USPAuthKit diretamente se consumir seus modelos. Evite resolver a raiz local e uma cópia remota do mesmo módulo no mesmo grafo.
- Mantenha uma instância de USPAuthClient ou de Pilot no MainActor por configuração. Escolha o fluxo antes de iniciar a sessão. Não rode dois registradores de push para a mesma instalação nem troque automaticamente para OAuth1 após erro.
- O piloto exige um caminho de retorno absoluto, sem credenciais, query ou fragmento. Use HTTPS com host ou um esquema privado com componentes separados por ponto, como `br.usp.tests.ecardoidc:/login`. Confira os registros antigos antes de atualizar. A restrição se aplica ao destino cadastrado. Os parâmetros enviados pelo provedor no retorno continuam a cargo do AppAuth. Consulte a [RFC 8252, seção 7](https://www.rfc-editor.org/rfc/rfc8252.html#section-7).
- Registre redirects no provedor e na variante. Encaminhe URLs recebidas pela cena, inclusive na abertura por link, para o método resume da instância. Se retornar false, preserve o roteamento dos outros recursos. Não registre URLs de retorno nem requisições de saída.
- O aplicativo é client público. Não inclua client secret. O acesso exige nova autorização do usuário na migração. Credenciais antigas não são convertidas. O navegador pode aproveitar SSO existente.

### Selecionar o fluxo por variante

Aplicativos que utilizam somente OAuth1 podem manter USPAuthKit como antes. Nas variantes em transição, vincule os dois produtos e retenha uma [USPAuthSelection](../../Sources/USPOIDCKit/USPAuthSelection.swift) por configuração no MainActor. Use o valor exato `oauth1` ou `oidc` definido no bundle antes de acessar o singleton, restaurar a sessão ou registrar push. Cada fábrica deve fazer toda a inicialização do respectivo serviço.

```swift
import USPAuthKit
import USPOIDCKit
import Foundation

@MainActor
func selectAuth(bundle: Bundle, legacy: () -> USPAuthService?, modern: () -> USPAuthClient?) -> USPAuthSelection? {
    USPAuthSelection(mode: bundle.object(forInfoDictionaryKey: "USPAuthMode") as? String,
                     makeOAuth1: legacy, makeOIDC: modern)
}
```

Em Objective-C, importe os dois módulos e use `initWithMode:makeOAuth1:makeOIDC:`. O [teste do consumidor](../../Spikes/OIDC/Harness/Tests/ObjectiveCClientTests.m) mostra o seletor. Uma configuração ausente ou desconhecida não executa nenhuma fábrica. Se a fábrica escolhida retornar nil, bloqueie a entrada e corrija a configuração. Nunca use o outro serviço como valor padrão.

- Encaminhe a URL para `selection.resume`. Preserve o roteamento do app se retornar false.
- Use apenas a propriedade ativa, `oauth1` ou `oidc`, para entrada, verificação e saída. Trate cancelamento, 401, 403 e falhas de rede dentro do fluxo escolhido. A seleção não troca de modo ao sair.
- Mantenha um único registrador de push. As APIs avançadas de dispositivos do Pilot exigem composição própria. O seletor não registra dispositivos nem converte tokens.
- Para trocar de variante, encerre a sessão anterior, concilie a associação de push e limpe os dados da conta antes de liberar a próxima variante. Exija novo login. Se a limpeza estiver pendente, bloqueie a retomada. O seletor não persiste o modo anterior nem apaga sessões por conta própria.

## 3. Trocar o fluxo de sessão

| Dependência atual | Integração proposta | Critério de aceite |
|---|---|---|
| Configuração por consumer key e secret | issuer, client, redirect e api confiáveis no inicializador Pilot | Nenhum parâmetro vem de uma URL recebida |
| WKWebView e ensureLoggedIn | login interativo via AppAuth ou restauração seguida de acesso protegido | Cancelamento não inicia o fluxo do app. Reautenticação explícita usa prompt=login |
| isLoggedIn e perfil em cache | hasLocalSession mais verificação na API | Presença local não garante validade remota. Não liberar fluxo protegido só pelo cache |
| userData e currentUser | identity com ProfileClaims configurável | Conferir issuer, subject e número USP. Vínculos de apresentação não autorizam recursos |
| wsuserid no corpo ou na URL | send com Bearer gerenciado pelo piloto | O backend extrai identidade e valida audiência. Nunca copiar access token, ID token, login ou número USP para wsuserid |
| updateNotificationToken | registerDevice após login, restauração e rotação de FCM | Um único registrador, nova associação na troca de conta e desativação testada |
| logout | Escolher saída local, revogação do app ou saída compartilhada | Limpar dados da conta e descartar respostas tardias em todos os caminhos |

O [USPAuthClient](../../Sources/USPOIDCKit/USPAuthClient.swift) é a entrada do piloto e-Card em Swift e Objective-C. Crie uma instância com o GET protegido completo e retenha-a no coordenador. Os nomes das claims e os escopos devem corresponder ao realm. A cada verificação, o cliente restaura ou inicia a sessão conforme necessário e exige sucesso no GET e número USP explícito.

```swift
import UIKit
import USPOIDCKit

@MainActor
func verifyAccess(client: USPAuthClient, presenter: UIViewController) async throws -> USPVerifiedIdentity {
    try await client.verify(from: presenter)
}
```

Em Objective-C, use `@import USPOIDCKit;` no target consumidor. O [exemplo compilável](../../Spikes/OIDC/Harness/check-ecard.sh) inclui o inicializador, callback de cena e seletores de saída. Chame na thread principal. O completion de verificação recebe identidade ou erro.

```objc
[client ensureIdentityFromViewController:presenter completion:^(USPVerifiedIdentity *identity, NSError *error) {
    if (error || !identity) return;
    // Atualize a apresentação da conta. A carteira exige autorização própria.
}];
```

A projeção contém nome, número USP e quantidade de vínculos. O corpo do GET é descartado. Os erros dos completions usam o domínio USPAuthClient, código 1 para verificação e 2 para saída. Na saída compartilhada, examine os dois indicadores mesmo quando o erro for nulo. O primeiro confirma a conclusão da saída do app e o segundo indica retorno do navegador. O retorno sozinho não confirma o fim do SSO. Se a limpeza local falhar, repita logoutLocally antes de verificar novamente.

Para requisições personalizadas, perfil completo ou registro de dispositivo em Swift, use a API Pilot diretamente. Evite criar dois clientes para a mesma configuração.

## 4. Migrar chamadas, cache e notificações

Para várias rotas, configure uma base HTTPS confiável sem query e use segmentos relativos em send. Alterar a URL base muda a chave da sessão. Usar um GET completo como base do host não habilita automaticamente as rotas de dispositivos. Não misture audiências. Os exemplos de [rede, identidade, push e saída](../../Spikes/OIDC/README.md) descrevem as operações disponíveis.

| Ocorrência | Reação do app |
|---|---|
| GET com 401 | O piloto permite uma renovação e uma repetição. Se persistir, diagnosticar emissão e audiência sem repetir em loop |
| Escrita com erro ou 403 | Não repetir automaticamente. Consultar o resultado no backend e tratar permissões |
| Falha transitória de rede ou leitura do Keychain | Preservar o estado recuperável. Oferecer nova tentativa sem liberar dados de outra conta |
| invalid_grant ou divergência de sujeito | Encerrar acesso, descartar dados visíveis e caches relacionados, solicitar remoção do FCM e voltar à entrada |
| Renovação sem ID token | identity pode falhar com missingIDToken. O acesso à API pode permanecer válido. Não interpretar o Bearer como perfil |
| Falha na desativação, revogação ou limpeza | Tratar cada falha, inclusive registro residual no Keychain. Confirmar limpeza antes de outra conta |
| Cancelamento do SSO | A saída local permanece. Não afirmar que o provedor encerrou as demais sessões |

Particione caches por ambiente, aplicativo e conta, usando o par issuer e subject como referência de identidade. Defina a validade offline por tipo de dado. Bloqueie a leitura dos caches antigos sem associação comprovada. Preserve componentes independentes, como o autenticador TOTP. No push, o app continua dono do Firebase. O callback solicita remoção, sem garantir que o Firebase ou o backend a concluíram.

## 5. Homologar, distribuir e reverter

1. Validar em HML o login inicial, cancelamento, retomada pelo redirect, restauração, acesso sem rede, concorrência, expiração, 401 e 403, troca de conta, push e as três saídas. Usar dois clients para verificar SSO, logout remoto e a janela de validade de tokens já emitidos.
2. Habilitar uma leitura por vez. Comparar os dados com resultado esperado em contas de teste. Só avançar para gravações com contrato de idempotência, autorização e tratamento de resultado desconhecido. Evidências devem conter versão, ambiente, resultado e código de erro sanitizado.
3. Bloquear expansão se houver acesso cruzado, push tardio para outra conta, exposição de credencial, perda de dados ou dependência de fallback inseguro. A aprovação deve abranger backend, Keycloak e app. Não presumir que o piloto cobre os demais consumidores.
4. Em regressão, suspender a distribuição. Manter a API legada disponível para versões antigas enquanto necessário. Reverter por configuração de versão homologada e exigir nova autenticação. Não restaurar uma sessão antiga por conveniência nem encaminhar JWT rejeitado à tabela legada.
5. Desativar OAuth1 por aplicativo após adoção verificada, versão mínima efetiva, conciliação de push e outbox e revisão de dependências de auditoria. A remoção da tabela é uma operação do backend, fora deste pacote.

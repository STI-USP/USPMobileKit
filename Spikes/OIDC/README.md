# Spike OIDC para iOS 15+

Pacote SwiftPM isolado para homologação. O produto USPAuthKit continua usando OAuth1. O host iOS deve adicionar este pacote local, importar OIDCSpike e manter uma instância de Pilot por configuração, no MainActor. Configure o redirect no app e no client público do realm. Use issuer e endpoint GET de teste HTTPS definidos pela equipe, sem valores vindos de links externos.

```swift
let pilot = try Pilot(issuer: issuer, client: clientID, redirect: redirectURL, api: readOnlyEndpoint)
if !pilot.hasLocalSession {
    try await pilot.login(from: presenter)
}
let response = try await pilot.read()
try pilot.logoutLocally()
```

Em nova abertura, o inicializador tenta restaurar a sessão. A propriedade `hasLocalSession` indica somente a presença de estado local. A API pode exigir renovação. A [política de restauração](../../docs/iterations/15-secure-session/walkthrough.md) descreve migração e recuperação de falhas. Encaminhe o retorno externo para pilot.resume(url) quando o navegador exigir. O método de saída remove a sessão local. O SSO e as credenciais no servidor podem permanecer ativos. Não use em produção.

## Verificação

Na raiz do repositório, execute `swift test --package-path Spikes/OIDC` para os testes de sessão no macOS. No diretório deste pacote, execute o esquema OIDCSpike em um simulador iOS para incluir AppAuth. Para o Keychain, execute o teste hospedado descrito no walkthrough. Veja [evidências e limitações](../../docs/iterations/14-oidc-spike/walkthrough.md).

A versão fixada do [AppAuth](https://github.com/openid/AppAuth-iOS/tree/3.1.0) usa licença Apache 2.0. A biblioteca cuida de discovery, PKCE, troca do código e validade dos tokens. A sessão coordena os chamadores, a persistência e a tentativa adicional de leitura.

# Iteração 23 — Distribuição experimental

O pacote local OIDCSpike passou a ser o produto USPOIDCKit no manifesto principal. O [guia de integração](../../integration/oidc-migration.md) explica como selecionar a branch e substituir o import. Spikes/OIDC conserva o host e exemplos. Os comandos antigos com --package-path Spikes/OIDC foram descontinuados.

## Compatibilidade

- Fontes movidas sem alteração para Sources/USPOIDCKit. Preservados Swift 5 no target, iOS 15, serviço do Keychain e diretório de persistência do piloto.
- USPOIDCKit usa o modelo USPAuthUser de USPAuthKit. Os produtos anteriores conservam o grafo de vinculação. A resolução do pacote agora inclui AppAuth-iOS 3.1.0 e pode conflitar com outra restrição de versão no consumidor. O vínculo com AppAuth é condicional ao iOS no novo target.
- O host usa os produtos da raiz. A ponte Objective-C continua no host. A mudança de nome e a remoção do manifesto aninhado exigem ajuste dos pilotos locais. Não foi criada tag ou alterado o e-Card.

## Validação

Na raiz, swift test registrou 130 aprovações e uma omissão prevista por ausência de UIKit no macOS. Os scripts de API e criptografia passaram. O novo teste de compatibilidade verifica o tipo público de perfil sem usar @testable.

No simulador iOS 26.5 passaram 51 testes OIDC e três de compatibilidade. Use o esquema agregado, pois o esquema individual do módulo não oferece ação de teste neste ambiente.

```sh
xcodebuild -scheme USPMobileKit-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -only-testing:USPOIDCKitTests -only-testing:USPMobileKitCompatibilityTests test
```

Os 15 testes hospedados e a verificação dos headers do e-Card passaram conforme o [roteiro](../22-oidc-migration/ecard.md). O linker avisou que o XCTest foi compilado para iOS 17 e o alvo de testes usa iOS 15. Continuam pendentes execução no mínimo suportado, aparelho físico, API estável e homologação com serviços reais.

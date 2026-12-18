# Iteração 14 — Spike local de autenticação

Branch `feature/oidc` a partir de `8fe90b9`. [Plano](plan.md) · [Pacote experimental](../../../Spikes/OIDC/README.md) · [STI-246](https://linear.app/sti-mobile/issue/STI-246)

## Mudanças e compatibilidade

O mínimo da raiz e do harness passa de iOS 14 para 15 por decisão do responsável. É uma quebra de compatibilidade para apps com deployment target 14 nos três produtos. Antes de publicar, revisar versionamento e mínimos dos consumidores. As declarações públicas Objective-C e o OAuth1 permanecem intactos, inclusive a exigência de registro em todo ensure com cache.

AppAuth 3.1.0 exige iOS 15 no [manifesto](https://github.com/openid/AppAuth-iOS/blob/3.1.0/Package.swift). A dependência está fixada no pacote isolado. Só o experimento resolve AppAuth, sem impor sua adoção a clientes do pacote raiz.

## Fluxo implementado no experimento

- Pilot recebe configuração confiável do app. Discovery, client público, authorization code com PKCE S256, state, nonce, navegador do sistema e troca de código usam AppAuth. A configuração atual pede openid e profile. A conclusão requer ID token e refresh token.
- O estado AppAuth usa arquivo NSSecureCoding no Keychain com acesso quando desbloqueado, restrito ao dispositivo. Há uma sessão por configuração de issuer, client, redirect e API. Uma nova conta exige saída anterior.
- Session compartilha uma operação de obtenção de token no MainActor. AppAuth decide a expiração. O double controla validade sem relógio real. A leitura GET envia Bearer ao endpoint configurado, impede redirecionamento e permite uma repetição após 401. O 403 retorna diretamente. Uma resposta atrasada para o token antigo reutiliza a substituição.
- invalid_grant encerra a sessão. Falhas transitórias preservam o estado. Uma falha de persistência impede a entrega da credencial e tenta remover o estado anterior. A saída cancela a operação local e impede regravação por resultado tardio.

## Reprodução

Na raiz, executar `swift test --parallel`, `python3 scripts/check-auth-public-api.py`, `bash scripts/check-auth-crypto.sh` e o [harness legado](../../../Tests/iOSSessionHarness/README.md). No pacote separado, ajustar o destino conforme os simuladores instalados.

```sh
cd Spikes/OIDC
swift test
dest='platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5'
xcodebuild -scheme OIDCSpike -destination "$dest" ARCHS=arm64 -parallel-testing-enabled NO test
cd Harness
xcodegen generate
xcodebuild -project OIDCHarness.xcodeproj -scheme OIDCHarness -destination "$dest" ARCHS=arm64 -parallel-testing-enabled NO test
```

O teste de Keychain requer o host de teste gerado pelo XcodeGen local. No executor SwiftPM sem host, a leitura inicial retornou erro de armazenamento. O erro original não preservava o OSStatus, portanto a causa exata não foi confirmada. Vault agora preserva o código. O mesmo cenário com host passou, incluindo ausência inicial, criação, substituição e remoção de bytes sintéticos. O projeto gerado é ignorado pelo Git.

## Pendências de homologação

Sem issuer, redirect registrado, client e API de HML confirmados, não houve login real, restauração de credenciais reais nem revogação administrativa. A saída implementada é local. Revogação remota, end_session, tratamento de SSO, mapeamento de claims e vínculos, escopos USP, troca de instalação e push permanecem pendentes. O app de teste hospeda apenas a validação de persistência. Não há integração no Cardápio ou na fachada USPAuthService. Confirmar também o contrato de 401 antes de ampliar para outras APIs. Não publicar o spike.

## Resultados locais

| Verificação | Resultado |
|---|---|
| Pacote raiz, macOS | 94 testes aprovados |
| API pública e HMAC | 5 headers inalterados e verificações criptográficas aprovadas |
| USPAuthSessionHarness, iOS 26.5 | 72 aprovados |
| Spike, macOS | 6 testes de sessão aprovados |
| Spike, iOS 26.5 | Os mesmos 6 e o teste de PKCE, state e nonce passaram |
| OIDCHarness, iOS 26.5 | 1 teste de Keychain aprovado |

Os relatórios finais dos três esquemas iOS têm zero falhas e zero testes ignorados. O linker avisou que o XCTest instalado foi compilado para iOS 17. Não houve execução no runtime iOS 15. A concorrência foi exercitada com dez leituras para um token expirado e dez respostas 401 antes da renovação, com uma única rotação em cada cenário.

# Resultado da iteração 13 de autenticação

Em 18/12/2026, a revisão do commit `8a5485c` produziu a [auditoria](audit.md) e o [plano de preparação](plan.md). O SDK já isolava o provider, mas a integração de sessão, registro e push ainda pressupõe o contrato legado. O plano separa o experimento de login da adoção pelas APIs e dispositivos.

Foi criado o [projeto no Linear](https://linear.app/sti-mobile/project/autenticacao-mobile-usp-oidc-e-keycloak-ad52cec7eee4) com STI-243 e três subtarefas de preparação. A pasta 13-journey-kit foi mantida intacta. Nenhuma mudança em código, APIs, persistência, dependências ou versões suportadas. Sem breaking changes.

## Validação da base

- `python3 scripts/check-auth-public-api.py` confirmou cinco cabeçalhos públicos inalterados.
- `bash scripts/check-auth-crypto.sh` passou nos quatro casos de auditoria, dois vetores conhecidos e isolamento concorrente.
- `swift test --parallel` terminou com sucesso após liberar o acesso ao cache do compilador. Os testes internos Objective-C foram verificados separadamente.
- [Harness iOS](../../../Tests/iOSSessionHarness/README.md) no iPhone 17 Pro simulado com iOS 26.5. O primeiro link tentou combinar x86_64 e arm64. A execução com os parâmetros abaixo passou em 67 de 67 testes, sem falhas ou testes ignorados.

```sh
xcodebuild -project Tests/iOSSessionHarness/USPAuthSessionHarness.xcodeproj \
  -scheme USPAuthSessionHarness -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -parallel-testing-enabled NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES IPHONEOS_DEPLOYMENT_TARGET=17.0 test
```

O ajuste de arquitetura e versão vale somente para o comando. A execução não comprova compatibilidade em runtime iOS 14. Não houve teste em dispositivo físico, acesso ao Keycloak, validação de APIs reais nem nova execução dos apps consumidores. A próxima etapa é fechar os contratos de HML e confirmar o piloto.

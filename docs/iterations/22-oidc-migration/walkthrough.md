# Iteração 22 — Migração OIDC e piloto e-Card USP

O e-Card USP foi escolhido para o piloto. A iteração anterior explorou o Cardápio. Seus testes permanecem como regressão. O [guia de migração](../../integration/oidc-migration.md) e o [checklist](../../integration/oidc-app-checklist.md) orientam a preparação de cada consumidor.

## Implementação

O host experimental usa callbacks próprios e uma ponte Objective-C para iniciar, restaurar e encerrar a sessão. A apresentação exige número USP explícito e sucesso em uma leitura protegida. A ponte descarta o corpo da resposta e não entrega tokens à interface. Os testes cobrem também ausência do número, acesso negado, resposta após logout e falha de limpeza.

O [roteiro do e-Card](ecard.md) registra a auditoria do consumidor e as dependências da carteira. O app, os produtos públicos do kit e a autenticação OAuth 1 permanecem inalterados. Não houve mudança de dependências ou de versão mínima.

## Validação local

- SwiftPM no macOS passou em 94 testes do kit e 36 do spike.
- No simulador iOS 26.5 passaram 51 testes do spike e 15 do host, incluindo quatro do e-Card.
- As verificações de API pública e criptografia passaram. O exemplo Swift do guia passou na verificação de tipos.
- O script check-ecard.sh validou a sintaxe Objective-C com os headers do app e o header Swift gerado para o host. A compilação completa do consumidor continua pendente.

O linker avisou sobre componentes de teste compilados para iOS 17 no alvo iOS 15. Não houve execução em iOS 15, iOS 17.6 ou aparelho físico. A homologação com Keycloak e backend, a emissão de cartões, Wallet e push continuam pendentes em STI-244, STI-245 e STI-246.

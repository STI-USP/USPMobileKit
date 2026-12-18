# Iteração 19 — Dispositivos no piloto iOS

[Plano](plan.md) · [Exemplo de integração](../../../Spikes/OIDC/README.md#registro-opcional-de-dispositivos) · [STI-247](https://linear.app/sti-mobile/issue/STI-247)

Antes, o spike mantinha uma sessão OIDC sem tratar o destino de push. O novo inicializador de Pilot aceita DeviceConfiguration opcional. Os consumidores do inicializador existente mantêm o comportamento anterior. Mudanças restritas a Spikes/OIDC, sem dependência Firebase, alterações no Keychain, OAuth1, produtos da raiz ou mínimo iOS 15.

## Instalação e ciclo de vida

- Installation cria um UUID no primeiro registro em Application Support/USP.OIDCSpike/installation-id, com escrita atômica e exclusão de backup. O UUID permanece após logout e troca de conta. Um novo contêiner gera outro identificador. Um arquivo corrompido gera installationUnavailable para evitar substituir o identificador silenciosamente.
- O app fornece o FCM atual após login ou restauração e a cada rotação. Não há fila de push persistente. DeviceRegistry serializa envios por instância na ordem de entrada e mantém a sessão original de cada chamada. Um envio com falha não impede o próximo. Uma sessão encerrada não pode iniciar outro PUT.
- A saída com revogação impede novas chamadas no piloto, aguarda registros em andamento e tenta desativar a instalação antes de revogar. Não cria UUID só para sair. Falha na desativação não impede a tentativa de revogação e limpeza local. Se a revogação também falhar, o erro dela tem precedência sobre DeviceError.deactivationUnconfirmed.
- O callback onTokenRemovalRequired sinaliza ao app o encerramento da sessão configurada, inclusive por invalid_grant ou saída local. O aplicativo é responsável por apagar o token com o Firebase e verificar o resultado. Uma sessão local encerrada não garante que o dispositivo parou de receber push.

## Contrato em discussão

| Operação proposta | Requisição |
|---|---|
| Registrar ou substituir o FCM | PUT /dispositivos/{installation_id} com app, plataforma (ios), versao e tokenFCM em JSON |
| Desativar antes de revogar | DELETE /dispositivos/{installation_id} sem corpo |

Ambas usam o cliente Bearer da iteração 17. A confirmação local exige HTTP 2xx. Não há repetição automática de escrita. O corpo não contém número USP, sid, wsuserid ou tokens OIDC. A associação de usuário, sessão e aplicativo é responsabilidade do servidor.

## Limitações

Usar um piloto por configuração. Uma operação em trânsito pode já ter sido processada quando o app sair. A ordenação no cliente não impede que uma mensagem atrasada alcance o backend após troca de conta. [STI-245](https://linear.app/sti-mobile/issue/STI-245) registra as decisões de vínculo, autorização, idempotência e desativação remota. Sem contrato de back-channel logout, não há garantia de desativação imediata com o app fechado. Não houve integração com Firebase, envio de push, migração de outbox, teste em dispositivo físico ou chamada ao Keycloak e ao backend de HML.

## Validação

Executar `swift test --package-path Spikes/OIDC --filter DeviceTests` e seguir os [comandos de reprodução](../14-oidc-spike/walkthrough.md#reprodução) para os esquemas iOS. Sete testes de dispositivos cobrem UUID, backup, contêiner novo, corrupção, formatos e sequência de PUT e DELETE, rotação, reenvio explícito, saída concorrente, troca de conta e erros. O transporte e o FCM são simulados.

- SwiftPM no macOS passou nos 36 testes do spike e nos 94 da raiz. Verificações de API pública e criptografia aprovadas.
- No simulador iOS 26.5, OIDCSpike passou em 44 testes e OIDCHarness em 3, sem falhas ou testes ignorados. O host conferiu também o registro sem configuração ou sem login.
- O linker do host avisou que XCTest foi compilado para iOS 17. Não houve execução no runtime iOS 15 nem nova execução do harness OAuth1, cujos produtos não mudaram.

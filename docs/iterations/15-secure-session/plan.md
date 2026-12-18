# Iteração 15 — Sessão segura

Base 50b54e1 em feature/oidc. O [spike](../14-oidc-spike/walkthrough.md) guardava o arquivo AppAuth diretamente e um erro de decodificação impedia criar Pilot.

## Escopo

1. Isolar o estado persistido do pacote experimental em um registro versionado. Preservar o endereço original no Keychain e a política de acesso apenas com o dispositivo desbloqueado.
2. Conferir issuer, client, redirect e API, verificando também a configuração interna de AppAuth. Migrar o arquivo da iteração 14 apenas quando compatível. Manter uma conta ativa por configuração e exigir saída para troca.
3. Permitir novo login após corrupção. Preservar registros de versões futuras e distinguir indisponibilidade do Keychain de ausência de sessão. Evitar gravação em cada GET sem rotação.
4. Exercitar restauração, atualização, isolamento e falhas com estados sintéticos e o Keychain no host. Reexecutar testes SwiftPM, contrato público e criptografia.

Aceite local exige que uma sessão incompatível nunca seja entregue e que uma falha transitória de leitura não apague o item. O estado local não confirma autorização remota. Sem integração de produção, modificação do legado, alteração do realm ou migração de dados OAuth1.

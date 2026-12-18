# Iteração 26 — e-Card no simulador

[STI-254](https://linear.app/sti-mobile/issue/STI-254) · feature/oidc nos dois repositórios. Kit em 1b83e7a e e-Card em e1c92b4b de develop, sem incorporar a feature/totp.

Exercitar USPAuthSelection e USPAuthClient no consumidor Objective-C com uma sessão em memória exclusiva de Debug no simulador. Usar o mesmo caminho de verificação do SDK para sucesso e recusa. Não gerar cartões, persistir sessão, registrar push ou iniciar OAuth1 no piloto. Manter lançamento normal e produtos separados. Fixar a revisão testada no consumidor.

Validar seleção, restauração em memória, rejeição, logout e comportamento do app. Rodar regressão, verificar exclusão em Release e publicar as duas branches. A homologação com serviços reais segue em STI-246.

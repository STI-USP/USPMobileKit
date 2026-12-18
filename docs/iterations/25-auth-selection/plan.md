# Iteração 25 — Seleção por variante

[STI-253](https://linear.app/sti-mobile/issue/STI-253) · feature/oidc · base acd9cd7

Permitir ao consumidor Swift e Objective-C escolher OAuth1 ou OIDC antes de configurar os serviços. Preservar os produtos separados e os caminhos atuais de quem usa apenas USPAuthKit. Disponibilizar no USPOIDCKit uma seleção imutável que constrói apenas o serviço escolhido, sem converter credenciais ou alternar após falha.

O host e-Card lê a variante do bundle. OIDC mantém a configuração local. OAuth1 usa armazenamento isolado para validar composição sem credenciais reais. Testar modos ausentes e inválidos, falhas de construção, callbacks, saída e consumo nos dois idiomas. Validar pacote, host, API legada e criptografia. Documentar o retorno controlado e os limites de homologação.

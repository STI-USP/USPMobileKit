# Iteração 26 — Cliente simulado para o e-Card

[STI-254](https://linear.app/sti-mobile/issue/STI-254) · [Plano](plan.md)

O consumidor pode criar USPAuthClient.simulated(denyingRead:) ou chamar simulatedClientDenyingRead: em Objective-C, exclusivamente no Debug do simulador iOS. A sessão é privada da instância e exercita verify e logoutLocally do cliente existente. O GET simulado pode aprovar ou retornar 403. O perfil é sintético. O navegador, SSO, dispositivo, revogação remota e persistência estão fora da simulação. O produto OAuth1 permanece inalterado.

No e-Card DEV, use o argumento -ECardOIDCPilot e acrescente -ECardOIDCDeny para simular recusa. Remova os argumentos para retornar à inicialização normal. A feature/oidc do e-Card parte de develop e não inclui a feature/totp.

Passaram 53 testes OIDC e cinco de compatibilidade no simulador iOS 26.5. SwiftPM no macOS registrou 130 aprovações e uma omissão por ausência de UIKit. API legada e criptografia passaram. O build Release de USPOIDCKit para simulador gerou o header do cliente sem o seletor de simulação. A homologação real segue pendente em STI-246.

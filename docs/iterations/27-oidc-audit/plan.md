# Iteração 27 — Segurança e compatibilidade

[STI-255](https://linear.app/sti-mobile/issue/STI-255) · base 085931c · feature/oidc

Auditar os limites do piloto antes de HML. Aplicar a mesma validação de URL de retorno na entrada e saída. Conferir endpoints no discovery e na restauração, sem presumir uma origem única para todos os serviços. Preservar as assinaturas públicas e o armazenamento. Verificar regressões em SwiftPM, iOS, host, compatibilidade Objective-C, criptografia e Release. Registrar o impacto de rejeitar configurações antes aceitas.

No e-Card, revisar logs e isolamento da simulação, atualizar a revisão fixa e testar ciclo de vida, fluxos normais e artefato Release. Manter a feature/totp separada. A validação é local, sem acesso a servidores de autenticação reais.

# Iteração 14 — Experimento OIDC iOS

Base `8fe90b9` na branch feature/oidc. Continuação da [auditoria](../13-oidc-readiness/audit.md) e de [STI-246](https://linear.app/sti-mobile/issue/STI-246).

Objetivo desta etapa local é exercitar o contrato assíncrono de uma sessão sem wsuserid. Manter um pacote experimental separado para não introduzir dependências nos produtos publicados nem alterar o registro OAuth1.

1. Elevar o mínimo dos produtos e do harness de iOS 14 para 15 conforme autorizado. Avaliar AppAuth 3.1.0 (mínimo 15) em um adaptador para login interativo em HML.
2. Isolar troca de credenciais, persistência e transporte. Provar concorrência, rotação, rejeição definitiva, falha transitória e logout durante renovação com relógio e doubles controlados.
3. Limitar o ensaio HTTP a leitura em origem autorizada. Verificar repetição única em 401 e ausência de repetição em 403.
4. Validar o pacote, os contratos públicos e o harness iOS. Registrar limites e decisões para HML no walkthrough.

Riscos principais são reativar sessão encerrada, divulgar tokens e alterar consumidores legados. A conclusão local exige testes sem serviços externos e preservação dos produtos do pacote raiz. Homologação depende de issuer, client, redirect, API e claims confirmados nas frentes STI-244 a STI-246. Registro de instalação e rollout ficam fora desta etapa.

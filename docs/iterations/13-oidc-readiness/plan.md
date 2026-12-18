# Iteração 13 — Preparação do USPMobileKit para OIDC

[STI-243](https://linear.app/sti-mobile/issue/STI-243) · [Auditoria](audit.md) · [Walkthrough](walkthrough.md)

## Objetivo e limite

Identificar o que impede testar OIDC com Keycloak no iOS, preservar a integração OAuth1 e definir como decidir se o piloto pode avançar. A entrega desta iteração é documental. Implementação, inclusão do AppAuth, configuração do realm, migração de dados e publicação ficam para etapas posteriores. O diretório distingue esta frente da [iteração 13 de jornadas](../13-journey-kit/plan.md).

## Decisões necessárias para homologação

| Frente | Entrega para iniciar o teste integrado | Decisões antes de expandir |
|---|---|---|
| [STI-244 · Keycloak](https://linear.app/sti-mobile/issue/STI-244) | Issuer e discovery de HML, client público, PKCE S256, redirect registrado, scopes incluindo openid, audience da API e exemplo sintético das claims | Formato e atualização de vínculos, duração e rotação, offline_access, alcance de end_session e SSO entre apps |
| [STI-245 · Backend](https://linear.app/sti-mobile/issue/STI-245) | API de leitura de teste, validação de assinatura, emissor, audience e expiração, respostas para token expirado e acesso negado | Coexistência sem fallback de JWT rejeitado, revogação remota, contrato de dispositivos, migração do outbox e desativação por API |
| [STI-246 · Mobile](https://linear.app/sti-mobile/issue/STI-246) | Piloto confirmado, variante HML, retorno ao app, conta de teste autorizada e inventário atualizado das requisições | Redirects dev/hml/prod, versão mínima, tratamento de push sem login e UX de troca de conta |

Cardápio é candidato. O time pode preparar testes locais com doubles enquanto aguarda HML. Nenhum prazo, client real ou TTL foi assumido.

## Sequência proposta após a auditoria

1. **Caracterizar o piloto.** Mapear por chamada o consumidor, método, host, credencial atual, audience esperada e segurança de repetição. Cobrir Swift e Objective-C. Confirmar se avisos, saldo e pagamentos compartilham API. Identificar usos de loginInWebView, currentUser e userData.
2. **Isolar o login em HML.** Avaliar versão do AppAuth, licença, SwiftPM e compatibilidade com iOS 14 antes de vincular uma dependência. Prototipar Authorization Code com PKCE no navegador do sistema, com state e nonce. Manter o callback e o estado transitório no provider. Mostrar perfil sem wsuserid, sem chamar registrar legado.
3. **Validar sessão e acesso.** Separar consulta de perfil da obtenção de credencial válida. Usar Keychain para estado OIDC. Verificar se a biblioteca já coordena a renovação antes de introduzir novo componente. Compartilhar uma renovação por sessão e descartar respostas de gerações anteriores. Apenas o access token segue para a API autorizada.
4. **Validar dispositivo e saída.** Negociar PUT idempotente por installation_id, associação pelo backend e troca de token FCM. Desativar instalação antes de revogar quando possível. Garantir limpeza local mesmo offline e definir reconciliação no servidor. Medir janela de push após encerramento remoto com app fechado.
5. **Planejar convivência.** Seleção explícita por app e ambiente. Versão nova exige autorização OIDC. Não converter credenciais nem reativar cache legado após erro. Manter suporte a versões antigas até versão mínima, métricas de uso e validação de auditoria/outbox. Em regressão, suspender distribuição e preservar o backend legado para versões anteriores. Testar downgrade com nova autenticação.

## Matriz de aceite do spike

| Cenário | Evidência exigida |
|---|---|
| Retorno válido, cancelado, duplicado ou com state divergente | Uma conclusão por tentativa, sem sessão criada em erro |
| Perfil sem wsuserid, vínculos ausentes ou múltiplos | Modelo público coerente e nenhuma chamada mobile legada |
| Reinício, Keychain indisponível, troca de ambiente ou usuário | Sem mistura de contas, sem tokens em defaults, logs ou telemetria |
| Dez chamadas com token expirado e rotação | Um refresh, persistência do novo estado e liberação de todos os aguardantes |
| 401 por expiração, segundo 401, 403, operação não idempotente | No máximo uma repetição segura, sem ciclo de refresh ou duplicação de operação |
| Rede indisponível e invalid_grant | Falha transitória preserva estado. Rejeição definitiva encerra a sessão e solicita login |
| Logout durante refresh e revogação no console | Resposta tardia não restaura sessão. Medir prazo de rejeição e efeito sobre SSO |
| Rotação FCM, duas instalações e troca de usuário | Nenhuma notificação destinada à conta anterior após desassociação |

Executar primeiro com relógio, transporte, store e provider controlados. Depois repetir em HML com dados de teste. Registrar versão da biblioteca, redirects de cada variante, tratamento de 401, UX e estimativa por app e para o conjunto, com premissas. Bloquear expansão se persistirem riscos de mistura de contas, push indevido ou credenciais expostas.

## Critério de conclusão da iteração 13

Achados rastreáveis, decisões externas com responsáveis por frente no Linear, estratégia de validação e limitações registradas. O aceite do spike é futuro e depende das três frentes acima.

# Ficha de migração OIDC por aplicativo

Copie esta ficha para o acompanhamento do app. Use uma por variante e siga o [guia de migração](oidc-migration.md). Registre referências de configuração pública e resultados sanitizados. Nunca cole credenciais ou respostas de perfil.

| Item | Registro da equipe |
|---|---|
| Aplicativo, variante, responsável, revisão e versão mínima | A preencher |
| Issuer, client público, scopes, redirects de entrada e saída | A confirmar com Keycloak |
| Claims e política de renovação, SSO e offline | A confirmar com Keycloak |
| API, audiência, versão e GET protegido para prova de acesso | A confirmar com backend |
| Origem SwiftPM, versão do SDK e estratégia para Swift ou Objective-C | A preencher |
| Armazenamento por conta, expiração offline, limpeza e reinstalação | A preencher |
| FCM, associação da instalação e encerramento remoto | A preencher |
| Indicadores, limite de regressão, responsável por parar e versão de retorno | A definir antes do piloto |

## Matriz de rotas

Crie uma linha por operação, inclusive acessos fora da tela de login.

| Funcionalidade | Chamador | Método e rota | Credencial atual | Audiência e contrato novo | Repetição segura | Teste e responsável |
|---|---|---|---|---|---|---|
| Leitura piloto | A identificar | GET a confirmar | A identificar | A confirmar | Uma vez após 401 | Pendente |

## Evidências para aprovação

- [ ] Modo definido no bundle, inicialização exclusiva do serviço escolhido e bloqueio após falha sem alternar o fluxo.
- [ ] Instalação limpa, atualização de versão legada e retorno após cancelamento.
- [ ] Callback correto por variante, rejeição de state incorreto e ausência de logs sensíveis.
- [ ] Login, restauração, perfil, vínculos ausentes e múltiplos, claims obrigatórias ausentes.
- [ ] GET sem credencial e audiência incorreta rejeitados pelo servidor.
- [ ] Dez chamadas simultâneas com uma renovação, 401 persistente limitado, 403 e escritas sem repetição pelo SDK.
- [ ] Indisponibilidade, Keychain bloqueado, revogação administrativa e troca de conta sem reutilizar cache.
- [ ] Rotação FCM, duas instalações, reinstalação, saída offline e push após revogação com app fechado.
- [ ] Logout local, revogação, SSO em dois clientes, cancelamento e reautenticação.
- [ ] Fluxos específicos do aplicativo, aparelho físico, mínimo suportado e versão atual de iOS.
- [ ] Decisão de liberação, plano de retorno testado e critérios de desligamento do legado acordados.

Para cada item, registre ambiente, build, resultado, evidência, data e responsável. Identifique explicitamente itens inaplicáveis e a justificativa. Um teste com double não equivale a homologação do provedor.

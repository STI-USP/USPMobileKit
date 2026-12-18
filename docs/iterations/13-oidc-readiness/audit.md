# Auditoria de preparação para OIDC no USPAuthKit

18/12/2026 · Base Git `8a5485c` · [Plano](plan.md) · [Validação](walkthrough.md)

**Conclusão** — É viável isolar um experimento de login. Para migrar um app completo, o ponto crítico é retirar a dependência de `wsuserid` do registro e das chamadas autenticadas. O provider alternativo dos testes já entrega um perfil, mas continua passando pelo registro legado.

## Evidências e consequências

Caminhos relativos a [Sources/USPAuthKit](../../../Sources/USPAuthKit). A coluna final descreve propostas para avaliação. A auditoria cobre o SDK iOS. O briefing de 08/12 é um rascunho. Tabela de sessões, políticas do realm, claims e outbox não foram verificados nos servidores.

| Área | Evidência no código | Impacto e preparação |
|---|---|---|
| Composição | `include/USPAuthService.h` e `Public/USPAuthService.m` expõem configuração com consumer key/secret, par OAuth1 mutável e métodos de registro. A configuração interna do app separa base e cabeçalho mobile. | Manter factories antigas. Projetar configuração OIDC própria por ambiente. Não deduzir o issuer da URL mobile nem guardar tokens novos nos campos públicos antigos. |
| Login | `Authentication/Provider/USPAuthenticationProvider.h` recebe presenter e devolve identidade. `Infrastructure/Browser/USPAuthBrowser.m` e `loginInWebView:` usam WKWebView. | Reaproveitar a entrada por presenter. Reservar a WebView ao legado. Validar retorno ao app e cancelamento com AppAuth e sessão de sistema. |
| Estado | `Authentication/USPAuthenticationCoordinator.m:39–62` usa recognizesSession para isLoggedIn e hasCachedCredential para o atalho de ensure. Em `USPOAuth1AuthenticationProvider.m:44–47` as condições verificam presença do par e, no primeiro caso, o provider da sessão. | Perfil em cache pode existir sem autorização utilizável. Definir separadamente leitura local, restauração e obtenção assíncrona de acesso válido. |
| Registro | O coordinator persiste identidade antes do registro. O teste `testLegacyBaselineCoordinatorRegistrationFailureLeavesCacheAvailable` documenta erro na primeira conclusão e cache disponível. | Definir se falha de push bloqueia login. Proposta de estado de registro pendente com repetição idempotente, independente da identidade. Preservar semântica OAuth1. |
| Perfil | `Public/USPAuthUser.m` normaliza wsuserid ausente como string vazia. `Profile/USPIdentity.m` inclui o campo nos metadados sintetizados. A fachada também expõe userData. | Não usar presença da chave para identificar o protocolo. Mapear sujeito por issuer e sub, número USP e vínculos conforme contrato. Evitar persistir JWT ou claims integrais como userData. |
| Persistência | `Legacy/Persistence/USPAuthSessionStore.m` grava par OAuth1, perfil, registro e push em NSUserDefaults. O wrapper Keychain histórico não é o store ativo. | Isolar estado OIDC no Keychain por ambiente, client e conta. Prever falha de gravação após rotação, reinstalação e troca de conta. Exigir nova autorização no upgrade. |
| APIs | `MobileBackend/USPMobileBackendClient.m:13–30` exige identificador e envia token no corpo de registrar, consultar e invalidar. O header Authorization encontrado no SDK pertence ao OAuth1Controller. | Não há autorização Bearer genérica para chamadas dos apps. Inventariar por recurso a audiência e o destino permitidos. Evitar encaminhar credenciais a outro host em redirects. |
| Push | `Authentication/USPAuthenticationCoordinator.m:88–109` usa wsuserid nas três operações. Atualização de push pode disparar registro. | Modelar instalação separada da conta e da sessão. Definir rotação FCM, desassociação e registro anônimo com backend. Evitar dependência direta do AuthKit em Firebase. |
| Logout | O comentário público promete invalidação remota. `USPAuthenticationCoordinator.m:111–126` cancela operações, incrementa a geração e limpa o store local. Invalidação é uma chamada separada. | Corrigir a documentação em mudança própria. Testar respostas tardias e definir escopo de logout local, revogação, SSO e desativação do dispositivo, inclusive offline. |
| Diagnóstico | `Public/USPAuthUser.m` inclui nome e wsuserid na descrição. O coordinator registra descrição de erro de push. | Revisar logs antes do piloto. Usar códigos sanitizados e fixtures sintéticas. Nenhuma exposição em produção foi verificada. |

## Consumidores e limites

O [inventário do Cardápio](../../modernization/consumer-api-inventory.md) é histórico. Ele aponta snapshot com userData em AuthenticationService.swift, avisos em AppFactory.swift e uso direto em DataAccess.m para Pix, boletos e saldo. Alterar a fachada isoladamente deixaria chamadas fora do fluxo de renovação. Revalidar revisão, dependência SPM e chamadas atuais antes de escolher o piloto. Não há evidência suficiente para estimar os dez apps.

Os testes em [USPAuthKitTests](../../../Tests/USPAuthKitTests) cobrem provider neutro, perfil, cache, cancelamento e compatibilidade. O provider neutro ainda entrega wsuserid. Falta demonstrar login sem esse campo, validade temporal, rotação concorrente e rejeição de callbacks de outra sessão OIDC. A [arquitetura vigente](../../authentication/architecture.md) permanece a referência do comportamento entregue.

## Atualização na abertura da branch OIDC

O diagnóstico acima retrata a revisão original. A base da iteração 14 é `origin/develop` em `8fe90b9`. A [correção de registro](../registro-sessao/walkthrough.md) substituiu o atalho de cache descrito acima. Agora cada ensure com identidade e credenciais chama registrar, inclusive se isRegistered já era verdadeiro. Uma falha mantém o perfil para tentar novamente, mas impede sucesso de ensure. Os testes testCoordinatorRetriesFailedRegistrationBeforeReturningCachedUser e testCachedRegistrationFailureDoesNotReturnUser cobrem o novo comportamento. Atualizações de push durante o login são enfileiradas. Portanto, o experimento sem wsuserid deve ficar fora desse caminho obrigatório de registro.

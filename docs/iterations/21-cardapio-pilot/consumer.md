# Mapa de integração do Cardápio USP

Revisão local do consumidor em develop, commit `4076254e`. Leitura estática em 18/12/2026, sem alterações no app. Caminhos relativos a Cardapio USP dentro do repositório do consumidor. Este mapa atualiza a [auditoria histórica](../../modernization/consumer-api-inventory.md) para o piloto.

| Local | Dependência observada | Antes de ativar no app |
|---|---|---|
| Projeto Xcode, project.pbxproj e Package.resolved local | iOS 16.6, USPMobileKit desde 2.3.2, lock em 2.3.2. Há referências simultâneas ao produto USPAuthKit, inclusive ao pacote antigo | Confirmar o grafo efetivo de linkage. Evitar carregar a versão remota da raiz e outra cópia local do mesmo módulo. O spike ainda é um package separado |
| App/AppDelegate.m:87–91, App/AppContainer.swift:63 | Bootstrap OAuth1 e composição do USPAuthenticationProvider | Selecionar uma única instância do adapter por variante e encaminhar callbacks da cena. Manter inicialização legada apenas para o caminho legado |
| Core/Service/AuthenticationService.swift:12–88 | AuthenticationProviding usa snapshot, completion Bool e logout síncrono | O adaptador do host respeita essa superfície. Revisar pontos que ignoram a injeção e instanciam o provider padrão diretamente |
| App/AppFactory.swift:145–166, Core/Service/DataModel.m:111 | Avisos obtêm wsuserid por closure. Estado de login depende do singleton | Trocar a própria construção da chamada por transporte autenticado assíncrono e consumir estado do adapter |
| Features/Profile/Presentation/ViewModel/ProfileViewModel.swift:67–103, 187–205 e 231–247 | Perfil lê dados e vínculos. Foto tenta identifier, wsuserid, loginUsuario e codpes como token | Não enviar identificadores como credenciais. Manter a foto fora do piloto até haver rota Bearer. Confirmar comportamento da tela se o login for numérico e a claim institucional faltar |
| Core/Service/DataAccess.m:159–222, 306–307, 515–523 e Features/RUCard/Data/CreditService.swift:101–107, 176–237 | Saldo, Pix, boletos e registro acessam autenticação diretamente | Confirmar audiência, formato de erros e idempotência com o backend. Não habilitar operações financeiras nesta prova |
| Core/Service/PushNotificationService.swift:216 | FCM encaminhado ao serviço legado | Escolher um único registrador por fluxo. Validar rotação, saída, exclusão e troca de conta segundo o [contrato experimental](../19-device-registration/walkthrough.md) |

## Critério para avançar do host ao app

Confirmar o piloto com a área mobile, cadastrar redirects próprios por variante e obter issuer, client, GET protegido e mapeamento das claims. Validar o corte de leitura antes de habilitar funcionalidades que usam o singleton. A troca isolada do provider não migra as operações dessa tabela. Não converter a sessão antiga, inserir Bearer em wsuserid ou recorrer ao OAuth1 quando a validação OIDC falhar.

# Piloto OIDC do e-Card USP

[Guia geral](../../integration/oidc-migration.md) · [STI-246](https://linear.app/sti-mobile/issue/STI-246) · [STI-250](https://linear.app/sti-mobile/issue/STI-250)

O e-Card USP foi escolhido pelo responsável. O laboratório é o host OIDCHarness no USPMobileKit. A primeira verificação cobre autenticação, GET protegido e projeção da identidade. **Não habilite a carteira a partir desse resultado.** O aplicativo ainda precisa de contratos próprios para perfis, cartão, foto e códigos.

## Preparar o host

| Parâmetro | Configuração |
|---|---|
| Diretório | Spikes/OIDC/Harness |
| Client | Público com PKCE S256, autorizado para o host de HML |
| Retorno de login | `br.usp.tests.ecardoidc:/login` |
| Retorno pós-logout | `br.usp.tests.ecardoidc:/logout` |
| Leitura | URL HTTPS completa do GET de teste. O backend deve recusar chamadas sem credencial ou com audiência errada |
| Claims | Definir numberClaim e affiliationsClaim com a equipe do Keycloak. Exigir número USP explícito. Não supor que preferred_username seja o número |

Os redirects são exclusivos do host. O identificador do bundle de testes continua br.usp.tests.oidcspike. Os redirects de cada variante do app real precisam de cadastro próprio. O exemplo usa domínios .invalid que o host rejeita. Para HML, copie [Pilot.example.json](../../../Spikes/OIDC/Harness/Pilot.example.json) para Host/Pilot.local.json dentro do diretório do host, informe valores públicos aprovados e gere novamente o projeto. O arquivo é ignorado pelo Git e incorporado ao app de teste. Não inclua segredos. Sem o arquivo, os testes locais ainda funcionam.

Na raiz do USPMobileKit, com o e-Card no diretório irmão e o ambiente Apple Silicon:

```sh
consumer="$PWD/../e-Card"
derived=/tmp/usp-oidc-host22
cd Spikes/OIDC/Harness
xcodegen generate
xcodebuild -project OIDCHarness.xcodeproj -scheme OIDCHarness \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath "$derived" ARCHS=arm64 -parallel-testing-enabled NO test
./check-ecard.sh "$consumer" "$derived"
```

Ajuste o destino para um simulador instalado. O script usa o módulo gerado USPOIDCKit, o SDK do simulador, o alvo iOS 17.6 e os arquivos reais UserServiceType.h e ContainerViewModel.h. Verifica sintaxe e seletores com clang -fsyntax-only. Não compila o app inteiro e não afirma conformidade com UserServiceType, que ainda exige token.

## Verificar o fluxo em HML

1. Abrir Host no Xcode. Entrar e verificar acesso. Conferir com o backend que o GET rejeita credencial ausente e só retorna 2xx para a audiência autorizada. A tela exibe presença do número e contagem de vínculos. O corpo da leitura é descartado.
2. Reiniciar, repetir o GET com sessão restaurada e testar 401, 403, indisponibilidade e revogação. Sem número USP, perfil ou ID token, a ponte falha sem fabricar identificador. Verificar comportamento quando um refresh omite ID token. A equipe deve decidir como recuperar o perfil.
3. Testar os três tipos de saída no host. Ignorar callback de outra operação e impedir que um resultado atrasado reabra uma conta. Homologar SSO com outro client. O host não registra FCM nem gera dados de carteira.

## Pontos de migração no app

Inspeção estática do checkout `../e-Card`, branch feature/totp em 9d3fa826. O projeto exige USPMobileKit desde 2.3.1 e o lock local resolve 2.3.2. Os caminhos abaixo são relativos a e-Card USP. Revalidar a revisão escolhida para a integração antes de editar o app.

| Local | Comportamento atual | Alteração necessária para adoção |
|---|---|---|
| App/AppDelegate.m:74, 140–145, 194–268 | Configura OAuth1, encaminha FCM e relê wsuserid em fluxos de ativação | Compor uma instância para a variante. Evitar registrar o mesmo FCM nos dois fluxos |
| App/SceneDelegate.m:103–159 | Consulta o singleton e retoma startWithToken | Encaminhar callbacks de login e saída à ponte e revalidar a conta antes de restaurar conteúdo |
| Features/Card/Presentation/Views/CardContainerViewController.m:619–662 | Só aceita login com wsuserid e chama startWithToken | Separar identidade confirmada da autorização para obter cartões. Preservar proteção contra logins concorrentes e caminho de cancelamento |
| Features/Card/Presentation/ViewModels/ContainerViewModel.h e Core/Services/Protocols/UserServiceType.h | startWithToken, downloadPassWithToken e fetchAllDataWithToken exigem uma string | Definir serviço de carteira autenticado sem credencial exposta à UI. Não fornecer sub, número USP, token vazio ou JWT nesses parâmetros |
| Core/Services/Implementation/UserServiceImpl.m:37–76, 123–127, 181, 276–309 | POST listarPerfis com versão 2, fotoCartao, repetição e caches próprios | Confirmar contratos Bearer, tratamento de ECARD_FALTA_FOTO e comportamento offline. Não confundir vínculos do perfil com cartões autorizados |
| Features/Card/Presentation/ViewModels/CardContentViewModel.m:33–65 e Views/CardContainerViewController.m:691–727 | loginUsuario participa da apresentação e de código de barras. Há fluxo separado de Wallet | Homologar o identificador e os dados oficiais do cartão. A ponte não produz códigos, imagem, passe ou autorização para acesso físico |
| Features/Card/Presentation/Views/CardContainerViewController+PhotoUpload.m e CardContainerViewController.m:903–921 | Fluxos de foto usam token legado. Logout limpa foto, flags e UI e pode iniciar novo login | Impedir nova entrada automática durante saída compartilhada. Verificar cache de foto, perfis, identidade, QR e troca de conta. Não apagar configuração ou chaves TOTP como efeito colateral |

## Fronteira Objective-C

Desde a iteração 24, a [API compartilhada](../../../Sources/USPOIDCKit/USPAuthClient.swift) pertence ao USPOIDCKit. O [exemplo compilável](../../../Spikes/OIDC/Harness/check-ecard.sh) importa o módulo com os headers reais do consumidor. Crie USPAuthClient na thread principal e retenha uma instância por configuração para verificação, callback e as três modalidades de saída. A conclusão entrega USPVerifiedIdentity ou erro sanitizado. Veja o [guia de integração](../../integration/oidc-migration.md).

A homologação real exige contratos do [Keycloak](https://linear.app/sti-mobile/issue/STI-244) e do [backend](https://linear.app/sti-mobile/issue/STI-245). Para expansão, preencher a [ficha por aplicativo](../../integration/oidc-app-checklist.md).

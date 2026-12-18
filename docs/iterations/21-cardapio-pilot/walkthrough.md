# Iteração 21 — Piloto do Cardápio no host iOS

> Registro histórico. A partir da iteração 22, use o [piloto e-Card USP](../22-oidc-migration/ecard.md) e os redirects atuais do host.

[Plano](plan.md) · [Mapa do consumidor](consumer.md) · [STI-249](https://linear.app/sti-mobile/issue/STI-249)

O host antes apresentava apenas um texto para os testes do Keychain. Agora oferece um fluxo interativo de homologação. O adaptador fica em [CardapioOIDCProvider.swift](../../../Spikes/OIDC/Harness/Host/CardapioOIDCProvider.swift). O arquivo CardapioContract.swift reproduz apenas os tipos necessários para compilar o host independente. Não o copie para o Cardápio. O script de verificação usa as declarações reais do consumidor no lugar dessa fixture.

## Executar localmente

Requer Xcode, XcodeGen e um simulador disponível. A partir da raiz do USPMobileKit, com os dois checkouts lado a lado, execute em Apple Silicon:

```sh
consumer="$PWD/../Cardapio USP"
derived=/tmp/usp-oidc-host21
cd Spikes/OIDC/Harness
xcodegen generate
xcodebuild -project OIDCHarness.xcodeproj -scheme OIDCHarness \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -derivedDataPath "$derived" ARCHS=arm64 -parallel-testing-enabled NO test
./check-cardapio.sh "$consumer" "$derived"
```

Se houver mais de um simulador com esse nome, use o UDID com a opção `-destination 'platform=iOS Simulator,id=UDID'`. O script usa os módulos do build Debug e os headers do checkout AppAuth no DerivedData. Executa swiftc -typecheck para iOS 16.6 com AuthenticationService.swift, AuthTestMode.swift e o novo adapter. Não compila o aplicativo consumidor inteiro.

## Configuração para HML

1. Confirmar em [STI-244](https://linear.app/sti-mobile/issue/STI-244) o client público e registrar `br.usp.tests.oidcspike:/login` e `br.usp.tests.oidcspike:/logout` para o host de testes. Os esquemas do Cardápio final serão próprios.
2. Confirmar com [STI-245](https://linear.app/sti-mobile/issue/STI-245) uma URL HTTPS de GET de leitura sem query, da audiência esperada. Exigir rejeição sem token ou com audiência incorreta. O host usa o status 2xx como confirmação e descarta o corpo, portanto um endpoint público não serve para esse teste.
3. Copiar [Pilot.example.json](../../../Spikes/OIDC/Harness/Pilot.example.json) para `Host/Pilot.local.json` dentro do Harness. Substituir issuer, clientID, protectedGET, scopes adicionais e os nomes de claim. Os exemplos .invalid são recusados. O JSON local é ignorado pelo Git, mas é incorporado ao app de testes. Usar somente configuração pública, nunca tokens, senhas ou client secret.
4. Gerar o projeto novamente, abrir o esquema OIDCHarness e executar Host. Sem configuração o app não faz chamadas. Com configuração, o app aguarda ação explícita inclusive após restauração. O host exibe presença do número USP e quantidade de vínculos, sem imprimir perfil ou tokens.

## Comportamento e aceite

- Entrar e aprovar o GET protegido antes de sinalizar sucesso. Uma falha mantém o adapter sem confirmação. Não há fallback para o singleton legado. isAuthenticated indica a última verificação positiva ainda associada a uma sessão local. Repetir ensureLoggedIn para uma nova verificação.
- Reiniciar e verificar acesso sem abrir o navegador se houver sessão. Testar falha de rede, 401 recuperável, 403 e sessão encerrada pelo administrador. Perfil ausente não substitui a decisão de acesso. O snapshot inclui numeroUSP e vinculo quando disponíveis e mantém identifier nulo.
- O logout síncrono de AuthenticationProviding é local. O host oferece as outras duas saídas diretamente pelo piloto. Confirmar com o usuário a saída compartilhada. Testar cancelamento e SSO em dois clients e garantir que um retorno antigo não reative o perfil.
- O host não ativa push, foto, pagamentos nem outras escritas. O app real ainda exige as mudanças do mapa. HML, aparelhos físicos e validação no consumidor continuam na [STI-246](https://linear.app/sti-mobile/issue/STI-246).

## Evidências locais

- O teste de tipos com os arquivos originais do Cardápio em 4076254e passou. Foi necessário informar o caminho dos headers AppAuthCore. O projeto gerado também precisou vincular diretamente USPAuthKit no app e nos testes para resolver os símbolos Objective-C de perfil e vínculo.
- OIDCHarness passou nos 11 testes, incluindo 7 novos de contrato, projeção de dados, restauração, falha, saída concorrente e configuração. O teste de controle de acesso usa um double de CardapioSession. O teste de projeção usa o modelo real USPAuthUser.
- No simulador iOS 26.5, os 51 testes do spike passaram. Os relatórios finais dos dois esquemas têm zero falhas e zero testes ignorados. As suítes SwiftPM do spike e da raiz passaram em 36 e 94 testes, respectivamente. API pública, criptografia e git diff --check aprovados.
- O linker do host avisou que o XCTest instalado foi compilado para iOS 17. Não houve execução nos runtimes iOS 15 ou 16.6. Não houve alteração nos produtos da raiz, no app consumidor ou no protocolo OAuth1. O harness separado do legado não foi repetido.
- Inspeção visual no iPhone 17 simulado sem configuração e com um JSON sintético em cópia temporária do app. As telas de preparação e de acesso foram exibidas. Não houve tentativa de login contra os domínios sintéticos.

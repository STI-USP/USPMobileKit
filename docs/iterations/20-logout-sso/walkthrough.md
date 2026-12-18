# Iteração 20 — Logout OIDC e SSO

[Plano](plan.md) · [Guia do piloto](../../../Spikes/OIDC/README.md#login-e-saída-compartilhada) · [STI-248](https://linear.app/sti-mobile/issue/STI-248)

O piloto já permitia limpeza local, desativação de instalação e revogação de refresh token. A nova opção solicita explicitamente o encerramento da sessão no navegador do sistema usando o [fluxo RP-Initiated Logout](https://openid.net/specs/openid-connect-rpinitiated-1_0.html). O pacote principal, o OAuth1, o formato do Keychain e o mínimo iOS 15 foram preservados.

## Escolha da operação

| API | Comportamento |
|---|---|
| login(from:) | Mantém o login anterior e permite SSO conforme a sessão do navegador e a política do realm |
| login(from:policy:additionalScopes:) | .shared preserva o padrão. .reauthenticate acrescenta prompt=login em uma nova tentativa interativa |
| logoutLocally() | Cancela a apresentação pendente e limpa o estado local sem iniciar revogação |
| revokeAndLogout() | Tenta a desativação configurada e a revogação, sem abrir uma saída de navegador |
| logoutIncludingSSO(from:postLogoutRedirect:) | Executa a saída do app e depois tenta a saída no navegador compartilhado |

A nova operação exige sessão ativa. Uma chamada sem sessão ou repetida enquanto a saída está em andamento lança RevocationError.noSession. O piloto retira o acesso local de imediato e bloqueia outro login até a conclusão. O encerramento do app segue a ordem da [iteração 19](../19-device-registration/walkthrough.md), inclusive a notificação ao app para remover o token FCM.

## Retorno e segurança

O pedido utiliza a configuração da sessão, o último ID token disponível ao iniciar a saída e um redirect confiável fornecido pelo app. O piloto exige que o endpoint anunciado seja HTTPS na origem do issuer. O AppAuth gera state por operação e correlaciona o retorno com a URL e o state esperados. O piloto também recusa respostas com erro explícito. Não registrar a URL, pois contém id_token_hint.

A operação retorna SSOLogoutResult. O consumidor deve avaliar os dois campos mesmo quando só uma etapa falhou.

| Campo | Resultados |
|---|---|
| application | completed, deviceDeactivationUnconfirmed, revocationFailed com o motivo ou unconfirmed. Em localCleanupFailed, repetir a limpeza local quando o Keychain estiver acessível. |
| browser | returned para retorno correlacionado sem erro, cancelled para cancelamento, unconfirmed para falha de apresentação, erro ou state inválido. endpointUnavailable, missingIDToken ou invalidRedirect impedem a apresentação. |

O navegador ainda pode ser usado se a revogação falhar. Cancelamento da tarefa cancela a etapa do navegador. Cancelamento ou erro não recria credenciais. A saída não mantém uma cópia extra do ID token para uma nova tentativa. Se a renovação anterior o omitiu, a saída do app continua e o resultado do navegador é missingIDToken, desde que o endpoint esteja disponível.

## Homologação pendente

[STI-244](https://linear.app/sti-mobile/issue/STI-244) e [STI-246](https://linear.app/sti-mobile/issue/STI-246) acompanham as decisões do realm e do piloto. Usar dois apps no mesmo realm, cadastrar os retornos por variante, validar a sessão compartilhada e o pedido de nova autenticação. Comparar as três saídas, testar cancelamento, verificar a aceitação do hint após revogação e medir o efeito no segundo app ao acessar a API e ao renovar. O callback não comprova revogação imediata de access tokens, sessões offline ou saída em todos os dispositivos. Não houve login real, acesso ao Keycloak ou teste entre apps.

## Validação local

Seguir os [comandos da iteração 14](../14-oidc-spike/walkthrough.md#reprodução). Para isolar os sete testes de navegador, acrescentar `-only-testing:OIDCSpikeTests/BrowserLogoutTests` ao comando xcodebuild do spike. O navegador simulado implementa OIDExternalUserAgent e usa o fluxo de retorno real do AppAuth. Os testes verificam prompt, state único, retorno estranho ou repetido, ausência de hint, endpoint recusado, erro explícito, revogação parcial e cancelamento antes ou durante a apresentação.

- No simulador iOS 26.5, o relatório final registrou 51 testes aprovados no OIDCSpike e 4 no OIDCHarness, incluindo a chamada pública sem sessão. Nenhuma falha ou teste ignorado.
- SwiftPM no macOS aprovou 36 testes do spike e 94 da raiz. API pública e criptografia aprovadas.
- O linker do host avisou que XCTest foi compilado para iOS 17. Nenhuma execução no runtime iOS 15 ou em aparelho físico. O harness OAuth1 não foi repetido porque os produtos da raiz não mudaram.

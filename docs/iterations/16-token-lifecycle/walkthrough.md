# Iteração 16 — Expiração, renovação e revogação

[Plano](plan.md) · [Guia do piloto](../../../Spikes/OIDC/README.md)

A base da iteração 15 já compartilhava a renovação e limitava o GET a uma repetição em 401. O estado restaurado agora também fornece a validade do access token ao coordenador. A alteração está restrita ao pacote experimental, sem mudança nos produtos da raiz, formato do Keychain, requisitos de plataforma ou dependências.

## Regras de acesso

- Session usa um relógio injetável. Data ausente, vencida ou igual ao instante atual força renovação. AppAuth mantém a decisão de antecipar a renovação de tokens próximos do vencimento.
- Depois da renovação, persistir a rotação antes de verificar se a nova credencial pode ser usada. Sem validade futura, recusar a leitura. Conferir o prazo novamente antes de cada envio.
- Falha transitória permite nova tentativa posterior. invalid_grant encerra a sessão e tenta remover o estado local. A política anterior de uma repetição para 401 e nenhuma para 403 permanece limitada ao GET de teste.

## Duas operações de saída

`logoutLocally()` mantém o comportamento anterior. A nova `revokeAndLogout()` retira a sessão do piloto, impede leituras posteriores e tenta limpar o Keychain imediatamente. Se houver renovação em andamento, aguarda o resultado para revogar o refresh token mais recente disponível no AppAuth. A resposta tardia não é persistida. Uma leitura já enviada pode ter chegado ao servidor.

A revogação segue a [RFC 7009](https://www.rfc-editor.org/rfc/rfc7009.html) para client público. O endpoint vem do discovery e o piloto exige HTTPS, host e porta do issuer. Um POST sem redirect envia token, token_type_hint e client_id no corpo. O transporte usa sessão efêmera e não repassa detalhes de erro ao consumidor.

| Resultado | Interpretação |
|---|---|
| Sucesso | Limpeza local concluída e HTTP 200 do endpoint. O servidor também pode responder 200 para token já inválido. |
| noSession | Nenhuma sessão ativa, inclusive se outra saída já começou. |
| endpointUnavailable | Ausência de endpoint confiável ou de refresh token utilizável. |
| notConfirmed | Transporte falhou ou resposta diferente de 200. A sessão local foi removida. |
| localCleanupFailed | A limpeza falhou e a revogação foi tentada. Antes de outra conta, repetir a limpeza local quando o Keychain estiver acessível. Um registro residual pode reaparecer ao reiniciar. |

## Limites

O piloto opera com uma conta por configuração. Aguardar a conclusão da saída antes de novo login. Um servidor que anuncie revogação em outra origem requer revisão do contrato. Não há fila persistente de revogação nem garantia de invalidação imediata do access token. SSO no navegador, end_session e desativação de push são operações separadas e ainda pendentes. A integração com o realm, expiração real e revogação pelo console dependem de HML.

## Validação

Usar os [comandos de reprodução](../14-oidc-spike/walkthrough.md#reprodução) do pacote experimental. A suíte SwiftPM do spike aprovou 14 testes no macOS. No simulador iOS 26.5, o relatório final do OIDCSpike registrou 20 testes aprovados (incluindo os mesmos 14) e o OIDCHarness aprovou 2 testes de Keychain, sem falhas ou testes ignorados. O linker do host avisou que o XCTest instalado foi compilado para iOS 17. Não houve execução em runtime iOS 15.

Os cenários exercitam limites de expiração, rotação durante saída, erro definitivo e transitório, estado AppAuth restaurado, ausência de endpoint, codificação do formulário e respostas simuladas de transporte. Não houve envio ao Keycloak. Na raiz, `swift test --parallel` passou nos 94 testes. As verificações de API pública e criptografia passaram. O harness OAuth1 não foi repetido porque os produtos da raiz permanecem inalterados.

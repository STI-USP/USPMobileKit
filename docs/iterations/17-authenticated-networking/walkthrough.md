# Iteração 17 — Cliente HTTP autenticado

[Plano](plan.md) · [Exemplo de integração](../../../Spikes/OIDC/README.md#chamadas-autenticadas)

Antes, Pilot.read criava uma sessão de transporte para cada tentativa e enviava GET à URL configurada. Agora Pilot.send compartilha um cliente por piloto e usa a sessão da [iteração 16](../16-token-lifecycle/walkthrough.md). A assinatura de read continua disponível, devolvendo os dados do GET na URL original.

## Contrato do piloto

- APIOperation define GET, POST, PUT, PATCH e DELETE. POST, PUT e PATCH recebem JSON já serializado pelo app. O SDK não valida o esquema. Respostas 2xx, inclusive 204, entregam APIResponse com status e Data. Ambos os tipos públicos são Sendable.
- O destino deriva da URL HTTPS configurada. Cada segmento é codificado separadamente. Segmentos vazios, pontos de navegação, controles, separadores e escapes pré-codificados são recusados antes do acesso à credencial. Query usa URLQueryItem. Uma base com query fixa só admite sua URL exata.
- A sessão URLSession é efêmera, sem armazenamento de cookies, cache ou credenciais HTTP. O delegate recusa redirecionamentos. O cliente monta Authorization com o access token vigente em cada envio. A interface pública não aceita headers arbitrários.
- Todas as operações podem renovar o acesso antes do envio. Apenas GET permite uma nova tentativa após 401. O coordenador compartilha a renovação e considera a possibilidade de o token já ter mudado. Escritas retornam o primeiro erro HTTP sem repetição pelo coordenador.

## Tratamento pelo consumidor

| Resultado | Significado |
|---|---|
| SessionError.invalidRequest | Destino ou combinação de parâmetros recusados localmente |
| SessionError.http(status) | Resposta fora de 2xx após a política de repetição. Inclui 403, redirects e segundo 401 |
| SessionError.signedOut ou invalidGrant | Sessão encerrada ou credencial rejeitada definitivamente |
| SessionError.unavailable | Transporte indisponível ou acesso sem validade utilizável. O erro de transporte original não é repassado |
| CancellationError | Cancelamento do chamador ou do transporte. Uma renovação compartilhada pode continuar atendendo outras chamadas |

A sessão descarta respostas bem-sucedidas após logout. Uma operação já enviada pode ter sido processada pelo servidor. A política de repetição do cliente não garante execução única no servidor.

## Escopo e limites

O pacote raiz, a API pública OAuth1, o esquema do Keychain, as dependências e o mínimo iOS 15 permanecem inalterados. O piloto não seleciona tokens para múltiplas audiências e não avalia permissões de rotas. O backend deve validar a audiência. A política de uma repetição por 401 de GET permanece provisória até confirmação dos erros em HML. Não houve acesso a APIs reais ou integração em app consumidor.

## Validação

Seguir os [comandos da iteração 14](../14-oidc-spike/walkthrough.md#reprodução). Para isolar o novo cliente, usar `swift test --package-path Spikes/OIDC --filter AuthenticatedAPITests`. O teste de cancelamento inicialmente expôs a ausência de Sendable no tipo de retorno. Após o ajuste, a suíte SwiftPM do spike passou nos 23 testes, incluindo 9 do cliente. No simulador iOS 26.5, OIDCSpike passou em 29 e OIDCHarness em 2, sem falhas ou testes ignorados. O linker do host avisou que XCTest foi compilado para iOS 17. O runtime iOS 15 não foi exercitado.

O transporte controlado verificou Bearer atualizado, URL e query, rejeição de destinos, corpo JSON, ausência de repetição de escritas, limites de 401, cancelamento e resposta após logout. O teste de redirect invocou o delegate diretamente. A suíte da raiz passou nos 94 testes e as verificações de API pública e criptografia passaram. O harness OAuth1 não foi reexecutado porque a raiz não mudou.

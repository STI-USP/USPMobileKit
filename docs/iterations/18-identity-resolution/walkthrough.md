# Iteração 18 — Identidade e vínculos

[Plano](plan.md) · [Uso no piloto](../../../Spikes/OIDC/README.md#perfil-institucional)

Antes desta iteração, o piloto usava a sessão OIDC para chamadas HTTP e não expunha a identidade. Agora `Pilot.identity(mapping:)` retorna um snapshot de apresentação na MainActor. O pacote experimental depende do produto local USPAuthKit via `../..`. Os produtos da raiz continuam independentes do AppAuth. Sem novas dependências externas, alterações nos headers, no mínimo iOS 15 ou no fluxo de registro OAuth1.

## Contrato experimental

| Origem no ID token | Destino | Regra |
|---|---|---|
| iss e sub | issuer e subject | Emissor configurado e sujeito textual não vazio. O par identifica a conta. |
| aud e azp | Conferência de contexto | O client deve constar em aud. Se houver mais de uma audiência, exigir azp do client. Se presente, azp deve coincidir. |
| numeroUSP | numeroUSP opcional | Nome configurável. Dígitos em texto preservam zeros à esquerda. Número inteiro não negativo é convertido para texto. |
| preferred_username e name | loginUsuario e nomeUsuario | Ausência ou tipo incompatível produz texto vazio. |
| email e phone_number | emailPrincipalUsuario e numeroTelefoneFormatado | Copia texto sem presumir domínio, verificação ou formatação adicional. |
| vinculos | USPAuthUser.vinculos | Nome configurável. Lista ausente ou nula produz lista vazia. A ordem é preservada. |

Cada vínculo aceita codigoUnidade e codigoSetor em inteiro ou dígitos e os textos nomeUnidade, siglaUnidade, nomeVinculo e tipoVinculo. Os códigos ausentes ou nulos usam o padrão zero do modelo legado. Códigos inválidos, itens sem nenhum campo reconhecido ou lista malformada geram invalidAffiliations. Número USP malformado gera invalidNumber. Esses erros de apresentação não apagam a sessão. Claims desconhecidas não são copiadas ao modelo. O campo legado wsuserid permanece vazio e nenhum endpoint de registro OAuth1 é chamado.

## Ciclo de vida

- O piloto lê exclusivamente o ID token da última resposta do AppAuth. O parser OIDIDToken extrai claims. As verificações de correspondência local não substituem a validação do fluxo de login pelo AppAuth ou a autorização no servidor. O snapshot pode estar desatualizado e não exige validade temporal do ID token para exibição.
- O registro v2 no Keychain ganhou subject opcional. Registros antigos com ID token recuperam o vínculo na leitura. Sem ID token e sem subject prévio, ainda não há como confirmar o sujeito anterior. A primeira resposta com ID token fixa o sujeito. Não há segunda cópia do perfil nem persistência em defaults.
- Na renovação sem ID token o vínculo com o sujeito é mantido. A leitura de perfil retorna missingIDToken. Não há fallback para o access token ou chamada a UserInfo. Um novo ID token com sujeito divergente bloqueia a gravação e a chamada HTTP, encerra a sessão e tenta remover o item. Uma inconsistência na restauração aciona a recuperação do armazenamento. Sem sessão ativa, identity lança signedOut.
- O contrato real de HML ainda precisa confirmar nomes e formatos, scopes adicionais e disponibilidade das claims no ID token. Dados disponíveis somente em UserInfo ou no backend exigirão outro caminho. Não houve homologação com Keycloak ou app consumidor.

## Validações

Para repetir o mapeamento, execute `swift test --package-path Spikes/OIDC --filter IdentityTests`. Para os esquemas no simulador, siga os [comandos da iteração 14](../14-oidc-spike/walkthrough.md#reprodução). Os testes usam dados sintéticos. A fixture de ID token exercita o parser e o armazenamento, sem validar assinatura ou autenticação real.

- SwiftPM do spike no macOS passou em 29 testes, incluindo 6 de mapeamento. A suíte raiz passou em 94 testes. Verificações de API pública e criptografia aprovadas.
- No simulador iOS 26.5, o relatório final do OIDCSpike registrou 37 aprovações, incluindo restauração, scopes opcionais e mudança de sujeito após uma renovação sem ID token. O host do Keychain passou nos 2 testes, incluindo acesso ao perfil sem sessão. Nenhuma falha ou teste ignorado nos dois esquemas.
- O linker do host avisou que o XCTest instalado foi compilado para iOS 17. Não houve execução em runtime iOS 15 nem nova execução do harness legado OAuth1, cujos produtos não mudaram.

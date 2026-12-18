# Iteração 15 — Restauração de sessão no iOS

[Plano](plan.md) · [Uso do piloto](../../../Spikes/OIDC/README.md)

A iteração 14 armazenava diretamente o arquivo de OIDAuthState e regravava o Keychain a cada leitura. O novo SessionStore mantém o endereço original e envolve o arquivo NSSecureCoding em um registro JSON versão 2 com a identificação da configuração. O adaptador salva no login e quando AppAuth substitui a resposta de token. O estado permanece no Keychain com acesso apenas enquanto o dispositivo estiver desbloqueado, sem sincronização.

## Comportamento na abertura

| Entrada | Resultado |
|---|---|
| Sem item | Pilot disponível para login |
| Arquivo binário legado do spike | Verifica o estado e atualiza o mesmo item. Se a gravação falhar, propaga o erro sem apagar o anterior |
| Registro v2 | Confere a chave de issuer, client, redirect e URL da API. Confere também o pedido original do AppAuth, HTTPS, cliente público, autorização local e refresh token |
| Item ilegível por falha do Keychain | Propaga a falha sem apagar. Tentar abrir novamente quando o armazenamento estiver disponível |
| Versão futura identificável | Retorna SessionStoreError.newerFormat e preserva os dados |
| Registro corrompido ou incompatível | Remove apenas o item da configuração consultada e permite autenticar novamente. Falha de remoção é propagada |

O formato anterior vinculava a API apenas pela chave do Keychain. A atualização não converte sessões OAuth1. O registro v2 não é legível pelo spike anterior. Antes de fazer downgrade, encerrar a sessão local na versão nova. A troca de usuário exige logout, com uma instância do piloto por configuração. A propriedade pública aditiva hasLocalSession não indica validade no servidor.

## Limites

A mudança está restrita a Spikes/OIDC. Não altera os produtos raiz, o mínimo iOS 15, os endpoints ou as dependências. Não houve teste contra HML, com dispositivo bloqueado real ou com reinstalação. Falhas de leitura e gravação foram simuladas. O login, a política de revogação e o logout remoto continuam dependentes de homologação.

## Validação

Seguir os [comandos da iteração 14](../14-oidc-spike/walkthrough.md#reprodução) para os esquemas OIDCSpike e OIDCHarness. No simulador iOS 26.5 foram aprovados 11 testes do spike e 2 do host, sem falhas ou testes ignorados. O host verificou criação, rotação e remoção no Keychain e isolamento de um item corrompido entre clients. A suíte do spike usou estados AppAuth sintéticos para validar migração e restauração. O linker avisou sobre XCTest compilado para iOS 17. Não foi executado runtime iOS 15.

No macOS, `swift test --package-path Spikes/OIDC` passou nos 6 testes de sessão e `swift test --parallel` passou nos 94 da raiz. Os scripts check-auth-public-api.py e check-auth-crypto.sh passaram. O harness legado da raiz ficou fora desta rodada porque seus produtos e contratos não mudaram.

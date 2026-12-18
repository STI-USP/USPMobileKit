# Iteração 24 — Cliente público Swift e Objective-C

[STI-252](https://linear.app/sti-mobile/issue/STI-252) · [Guia de integração](../../integration/oidc-migration.md)

O host mantinha uma ponte própria para o e-Card e coordenava as saídas diretamente com Pilot. Agora uma instância de USPAuthClient no USPOIDCKit atende os dois idiomas no iOS. A configuração rejeita nomes de claims vazios ou iguais. A verificação requer uma leitura protegida e número USP explícito. USPVerifiedIdentity expõe nome, número e contagem de vínculos para apresentação. Autorizar cartões continua a cargo da API da carteira.

O cliente invalida verificações pendentes na saída, bloqueia a reutilização após falha conhecida de limpeza local e separa o resultado da revogação do retorno do navegador. Os completions Objective-C usam erros sanitizados. A API Swift Pilot segue disponível para operações de rede e dispositivos.

## Compatibilidade e validação

Mantidos produtos separados, iOS 15, dependências, persistência e headers OAuth1. A unificação fica para etapa posterior sem versão definida. O host substitui a ponte interna anterior. O app e-Card permanece inalterado.

- SwiftPM no macOS registrou 130 aprovações e uma omissão prevista por ausência de UIKit. Passaram os scripts de API pública e criptografia.
- No simulador iOS 26.5, o esquema USPMobileKit-Package passou em 51 testes OIDC e três de compatibilidade.
- O [roteiro do host](../22-oidc-migration/ecard.md) passou em 19 testes. Casos novos cobrem importação direta em Objective-C, claims ambíguas, cancelamento do navegador, falha de limpeza durante revogação e verificação enfileirada antes da saída. O script check-ecard.sh compilou em modo de sintaxe os seletores do módulo junto aos headers do e-Card.

O linker avisou sobre XCTest compilado para iOS 17 no alvo de teste iOS 15. Permanecem pendentes execução no mínimo suportado e em dispositivo físico, compilação do aplicativo completo e homologação com Keycloak e backend. Não houve publicação de tag.

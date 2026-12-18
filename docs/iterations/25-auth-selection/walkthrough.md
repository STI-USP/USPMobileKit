# Iteração 25 — Coexistência por configuração

[STI-253](https://linear.app/sti-mobile/issue/STI-253) · [Guia de migração](../../integration/oidc-migration.md)

O host inicializava diretamente o cliente OIDC. Agora o aplicativo escolhe o fluxo no início da execução. USPAuthSelection fica em USPOIDCKit e aceita duas fábricas síncronas em Swift ou Objective-C. Apenas a selecionada executa. Uma configuração desconhecida ou uma fábrica sem serviço resulta em nil. A seleção é imutável e mantém o serviço escolhido após erro ou logout. O encaminhamento de URL retorna false no OAuth1.

O host recebe USPAuthMode do build setting USP_AUTH_MODE. A variante oidc continua exigindo Pilot.local.json. A variante oauth1 compõe USPAuthService com armazenamento isolado e exibe o modo ativo, sem login real. O e-Card permanece inalterado. Os produtos continuam separados, com as mesmas dependências, versões mínimas e API legada.

## Limites e retorno

O seletor não registra push, migra credenciais ou libera cartões. O app deve coordenar a limpeza da sessão anterior, caches e associação do dispositivo antes de uma mudança de variante. O retorno requer autenticação nova. O roteiro do piloto ainda depende dos contratos do Keycloak e do backend e de testes no aplicativo real.

## Validação

- SwiftPM no macOS registrou 130 aprovações e uma omissão por ausência de UIKit. Os scripts de API pública e criptografia passaram.
- No simulador iOS 26.5 passaram os 51 testes OIDC e cinco de compatibilidade do esquema USPMobileKit-Package. Os testes de seleção cobrem modo inválido, execução exclusiva das fábricas, falha de construção, callback, 403 e saída.
- Os exemplos Swift do guia passaram na verificação de tipos para iOS 15. O script check-ecard.sh validou os headers do consumidor e módulos gerados. O XCTest do ambiente usa iOS 17 e gera aviso ao vincular o alvo de testes iOS 15. O mínimo suportado e aparelho físico ainda precisam de validação em execução.
- O primeiro lançamento do host falhou com Mach −308 no simulador. Repetindo em sequência o [roteiro do host](../22-oidc-migration/ecard.md), passaram os mesmos 22 testes na variante padrão e com USP_AUTH_MODE=oauth1. Os valores oidc e oauth1 foram confirmados no Info.plist de cada build.

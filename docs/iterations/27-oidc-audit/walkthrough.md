# Iteração 27 — Auditoria local do USPOIDCKit

[STI-255](https://linear.app/sti-mobile/issue/STI-255) · [Regras para os consumidores](../../integration/oidc-migration.md)

## Achados e correções

O login validava apenas parte dos componentes de redirect e a saída tinha uma lista própria de esquemas proibidos. Agora OIDCURLs valida os destinos configurados em ambos os fluxos. O login rejeita também identificadores de cliente vazios ou compostos de espaços. URLs de autorização e token precisam ser absolutas, HTTPS, com host e sem credenciais ou fragmento. O discovery e a restauração aplicam a mesma verificação. A comparação com o issuer configurado continua obrigatória. O validador não restringe os hosts de autorização e token ao domínio do issuer.

A restrição de esquema privado com componentes separados por ponto segue a convenção da [RFC 8252, seção 7.1](https://www.rfc-editor.org/rfc/rfc8252.html#section-7.1). Exigir caminho e excluir query no destino cadastrado são decisões deste piloto. Os parâmetros dinâmicos da resposta continuam sendo tratados pelo AppAuth.

## Compatibilidade e riscos

- Sem mudança nas assinaturas, no mínimo iOS 15, nas dependências ou na chave do Keychain. OAuth1 e OIDC seguem em produtos separados.
- Configurações anteriormente aceitas podem exigir novo cadastro. Verifique login e saída antes de atualizar. A sessão com endpoints incompatíveis segue a política de descarte do SessionStore. O cliente pode precisar de novo login.
- A revisão de código confirmou a separação do Keychain por configuração, o uso de acessibilidade restrita ao dispositivo desbloqueado, o bloqueio de redirects na API autenticada e a repetição limitada a GET. Não foram encontradas chamadas diretas a print ou NSLog em Sources/USPOIDCKit. Essa inspeção não cobre os logs internos de terceiros.
- A homologação real continua aberta em [STI-246](https://linear.app/sti-mobile/issue/STI-246). Verificar redirects por variante, audiência da API, renovação sem ID token, SSO, revogação e push. Não houve teste de dispositivo físico ou execução no iOS mínimo.

## Evidências

SwiftPM registrou 133 aprovações e uma omissão prevista por falta de UIKit no macOS. Os scripts de API pública e criptografia passaram. No simulador iOS 26.5 passaram 58 testes OIDC e cinco de compatibilidade. O build Release do módulo para simulador gerou a interface de USPAuthClient sem o seletor simulado.
O host passou em 22 testes no simulador e o check-ecard.sh validou os seletores com os headers da worktree do e-Card. O aviso sobre XCTest compilado para iOS 17 no alvo de testes iOS 15 permanece.

# Iteração 18 — Resolução de identidade

Base `14e4310` em `feature/oidc`. O [piloto](../../../Spikes/OIDC/README.md) autentica e acessa a API, mas o consumidor ainda não recebe o perfil institucional.

1. Usar o produto local USPAuthKit no pacote de teste para reaproveitar USPAuthUser e USPAuthVinculo sem alterar os headers ou o caminho OAuth1.
2. Obter apenas as claims do ID token da sessão AppAuth. Conferir emissor, audiência e sujeito. Recusar mudança de sujeito durante renovação. Expor identidade por issuer e sub, número USP independente e perfil de apresentação sem wsuserid.
3. Configurar os nomes das claims institucionais e os scopes adicionais sem fixar o contrato de HML. Tratar vínculos opcionais, múltiplos e incompletos sem encaminhar objetos inválidos ao mapper Objective-C.
4. Validar mapeamento sintético, restauração, renovação, saída e regressões no SwiftPM, simulador e host Keychain. Documentar a diferença entre perfil local e autorização.

A entrega fica restrita ao spike. Não consultar APIs reais, interpretar o access token, duplicar persistência ou inferir permissões a partir do perfil. O aceite local exige exemplos executáveis, testes determinísticos e ausência de alterações nos produtos da raiz.

# Iteração 23 — USPOIDCKit via SwiftPM

[STI-251](https://linear.app/sti-mobile/issue/STI-251) · feature/oidc · base b5c8e21

O manifesto aninhado dependia da raiz por caminho local. Para que o e-Card possa selecionar OIDC pela URL do kit, mover fontes e testes para a raiz, publicar um produto experimental separado e usar esse produto no host. Preservar o namespace persistido, o mínimo iOS 15 e a API OAuth1. Manter AppAuth 3.1.0 apenas no grafo de vinculação iOS do novo módulo. Documentar a resolução compartilhada e o risco de conflito de versão.

Validar manifesto, suíte SwiftPM, testes iOS, host, compatibilidade Objective-C e importação pública. A conclusão exige consumo sem referência ao pacote local antigo. A estabilização da API, integração no app, homologação e tag ficam para etapas próprias.

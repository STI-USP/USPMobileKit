# Iteração 24 — API de autenticação

[STI-252](https://linear.app/sti-mobile/issue/STI-252) · feature/oidc · base 3886f34

A ponte Objective-C do e-Card vive no host e exige coordenação manual da saída. Promover o acesso verificado para um cliente compartilhado Swift e Objective-C no iOS 15+, mantendo Pilot, a API OAuth1 e o armazenamento. Exigir GET protegido e número USP, preservar a proteção contra resultados tardios e distinguir saída local, revogação e SSO.

Validar a API pública, os seletores com o módulo gerado e os headers do consumidor, os testes de sessão e a regressão do kit. O app real, a criação de tag e a homologação com o provedor permanecem fora da entrega.

Decisão confirmada pelo responsável durante a iteração — manter USPOIDCKit como produto separado da iteração 23. O manifesto e a versão do USPAuthKit permanecem inalterados.

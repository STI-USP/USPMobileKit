# Iteração 20 — Logout OIDC e SSO

Base `ca17ddb` em `feature/oidc`. [STI-248](https://linear.app/sti-mobile/issue/STI-248) · [Integração de dispositivos](../19-device-registration/walkthrough.md)

O piloto já oferece saída local e revogação com desativação opcional de dispositivo. Falta oferecer uma ação explícita para encerrar a sessão de navegador compartilhada e distinguir resultados parciais.

1. Preservar APIs existentes e SSO padrão. Oferecer pedido de nova autenticação com prompt=login.
2. Preparar [RP-Initiated Logout](https://openid.net/specs/openid-connect-rpinitiated-1_0.html) pelo AppAuth com endpoint de discovery HTTPS na origem do issuer, ID token hint e redirect pós-logout confiável. Não registrar a URL de saída.
3. Coordenar desativação, limpeza local, revogação e etapa no navegador. Separar resultados e impedir que cancelamento, erro ou callback tardio restaurem credenciais ou afetem outra sessão.
4. Testar a construção do pedido, state, redirect, erros, cancelamento e resultados parciais sem Keycloak real. Reexecutar suítes do spike, host e raiz. Atualizar o Linear após publicação.

Aceite local exige que só a nova ação abra a saída compartilhada. A confirmação do retorno não prova invalidação imediata de tokens de outros apps. A homologação da política do realm, redirects e efeito em outros apps depende de STI-244 e STI-246. Sem mudanças nos produtos da raiz ou no OAuth1.

# Iteração 19 — Registro de dispositivos

Base `8a30260` em `feature/oidc`. [STI-247](https://linear.app/sti-mobile/issue/STI-247) · [Contrato de backend pendente](https://linear.app/sti-mobile/issue/STI-245)

O piloto já conhece a sessão e o perfil. Falta identificar a instalação independentemente do usuário e atualizar o destino de push quando o token FCM mudar.

1. Criar um UUID por instalação no contêiner do app, excluído de backup. Não derivar o UUID de perfil, hardware ou credenciais.
2. Oferecer registro opcional após login/restauração e na rotação FCM. Usar o cliente autenticado existente, sem Firebase no SDK e sem persistir o token de push. A falha de registro não bloqueia o login.
3. Serializar as atualizações da mesma instalação. Na saída remota, aguardar envios anteriores, tentar a desativação antes de revogar e sinalizar ao app que deve excluir o token local. Preservar a saída local sem chamadas de rede.
4. Exercitar persistência, reinstalação simulada, troca de sessão, falhas e concorrência com dados sintéticos. Rodar SwiftPM, simulador e host Keychain. Registrar evidências e dúvidas no Linear.

O aceite local exige ausência de dados do usuário no corpo, nenhum envio por sessão inativa e limpeza local mesmo com backend indisponível. PUT e DELETE em dispositivos são hipóteses de homologação. Sem alteração do backend, outbox, Firebase, apps reais ou produtos da raiz.

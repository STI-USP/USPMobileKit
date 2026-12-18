# Iteração 16 — Ciclo de vida das credenciais

Base 9b0de8f em feature/oidc. Continuação da [sessão segura](../15-secure-session/walkthrough.md) no pacote experimental. O AppAuth 3.1.0 já trata vencimento conhecido, mas assume validade indefinida se não houver data. A saída atual é apenas local.

1. Exigir validade temporal para liberar Bearer. Forçar renovação se a validade estiver ausente ou vencida, mantendo o mecanismo de renovação antecipada do AppAuth e a coordenação existente. Preservar a rotação mesmo quando o novo acesso não puder ser usado.
2. Adicionar saída explícita com revogação do refresh token para client público, conforme [RFC 7009](https://www.rfc-editor.org/rfc/rfc7009.html). Usar somente endpoint HTTPS do discovery na origem do emissor, sem redirect. Bloquear novas leituras, limpar localmente e aguardar eventual rotação antes do envio.
3. Distinguir falha remota de sucesso local e manter logoutLocally disponível. Evitar duplicar solicitações, apagar uma sessão posterior ou registrar credenciais em erros.
4. Testar limites de validade com relógio controlado, 401, falha transitória, invalid_grant, concorrência e revogação simulada. Validar com SwiftPM, simulador, Keychain hospedado e verificações de compatibilidade da raiz.

Aceite local exige que nenhum acesso vencido seja usado e que uma resposta tardia não restaure a sessão encerrada. Sem mudança de OAuth1, SSO global, push ou configuração real do Keycloak. A revogação no servidor ainda exige HML.

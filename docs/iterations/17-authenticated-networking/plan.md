# Iteração 17 — Requisições autenticadas

Base `3ca0934` em `feature/oidc`. A [iteração 16](../16-token-lifecycle/walkthrough.md) já gerencia validade, renovação compartilhada e revogação. O piloto só oferece um GET para uma URL fixa.

## Objetivo e escopo

Permitir que o app use a sessão do piloto para acessar rotas da API configurada, sem manipular tokens. Conservar read(), OAuth1, o formato da sessão e os produtos da raiz. A configuração continua responsável por apontar para uma única API de confiança. A audiência correta depende do backend e do realm.

1. Criar interface tipada de GET, POST, PUT, PATCH e DELETE, com segmentos relativos, query e corpo JSON nas escritas aplicáveis. Devolver status e dados ou erro tipado.
2. Restringir destinos ao HTTPS configurado. Rejeitar caminhos ambíguos antes de obter credenciais, bloquear redirects, cookies e cache e evitar expor requisições em erros.
3. Reaproveitar Session e sua renovação compartilhada. Limitar a repetição após 401 a uma vez para GET. Não repetir escritas nem 403. Descartar resposta tardia após saída e respeitar cancelamento.
4. Validar com transporte controlado, testes de concorrência existentes, SwiftPM, simulador e verificações da raiz. Documentar limites para HML.

Aceite local exige que o consumidor não possa substituir destino ou autorização, que a repetição use a credencial atualizada e que nenhuma operação de escrita seja reenviada pelo coordenador. Não integrar apps, alterar contratos do backend ou enviar dados reais.

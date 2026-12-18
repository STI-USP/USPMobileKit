# Iteração 21 — Integração piloto do Cardápio

Base `663a73e` da feature/oidc. [STI-249](https://linear.app/sti-mobile/issue/STI-249) · [Homologação STI-246](https://linear.app/sti-mobile/issue/STI-246)

Preparar um corte executável de login, perfil, leitura autenticada e saída usando o contrato do Cardápio USP. O repositório do consumidor está em develop, revisão 4076254e. Manter todas as alterações no USPMobileKit. O Cardápio é candidato à homologação.

1. Revalidar dependências, ponto de composição e acessos diretos ao legado. Identificar os fluxos que não podem migrar apenas com a troca do provider.
2. Adaptar Pilot ao contrato AuthenticationProviding no host. Exigir leitura GET de homologação antes de entregar sucesso, sem inserir credenciais OIDC no snapshot. Proteger contra resposta tardia após logout.
3. Permitir configurar localmente o host com dados públicos de HML e roteamento de callbacks. Manter o host inativo sem configuração e sem chamadas automáticas. Não habilitar pagamento, alteração de dados ou push real.
4. Exercitar o adaptador com doubles, validar o contrato com os arquivos reais do app, compilar o host e executar as suítes de regressão. Publicar na branch e atualizar o Linear.

Aceite local exige compilação do adapter contra o contrato atual, testes de sucesso, erro, restauração e logout e roteiro de homologação. A integração no app e a validação real dependem da confirmação de ambiente, API, client e redirects em STI-244, STI-245 e STI-246.

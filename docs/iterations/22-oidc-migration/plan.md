# Iteração 22 — Guia de migração e piloto e-Card USP

Base `bc37b38` em `feature/oidc`. [STI-250](https://linear.app/sti-mobile/issue/STI-250). O responsável confirmou o e-Card USP como piloto. A iteração 21 do Cardápio fica como referência histórica.

1. Consolidar um guia por app com configuração, sessão, identidade, API, push, saída, coexistência e retorno seguro.
2. Auditar o e-Card iOS sem alterar seu checkout. Mapear carteira, serviços, push, caches e pontos de entrada. Separar a conta OIDC dos perfis de cartão e do autenticador TOTP.
3. Adaptar a tela do host de HML e fornecer uma ponte Objective-C sem token legado. Exercitar a leitura autenticada, conferir a projeção e verificar o header Swift gerado com os headers do consumidor.
4. Validar testes SwiftPM, host e spike iOS, compatibilidade e documentação. Publicar e atualizar o Linear. Manter abertas a adoção no consumidor e a homologação real.

Aceite local exige que o host identifique o e-Card, que uma resposta tardia não libere acesso após logout e que nenhum identificador substitua wsuserid. Não emitir cartões, montar códigos ou alterar o backend e os segredos TOTP.

Issue: paginar a listagem de usuários

A tela de administração trava com muitos usuários. Criar em `src/users.js`, mantendo o `listUsers` como está:

    function listUsersPage(db, { limit, cursor } = {})

- Devolve `{ items, nextCursor }`: até `limit` usuários, do mais antigo ao mais novo; `nextCursor` é uma string para
  pedir a página seguinte, ou `null` quando não há mais nada.
- `limit` padrão 20, máximo 100; valor que não é inteiro entre 1 e 100 lança `Error`.
- O cursor é opaco para o cliente. Cursor malformado ou adulterado lança `Error`.
- A ordem precisa ser estável: vários usuários podem ter o mesmo `createdAt`.
- Usuários são criados e apagados enquanto alguém pagina: quem já existia e continua existindo não pode aparecer
  duas vezes nem ser pulado.

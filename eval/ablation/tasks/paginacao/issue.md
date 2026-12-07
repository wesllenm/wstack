Issue: paginar a listagem de usuários

A tela de administração trava com muitos usuários. Criar em `src/users.js`, mantendo o `listUsers` como está:

    function listUsersPage(db, { limit, cursor } = {})

- Devolve `{ items, nextCursor }`: até `limit` usuários, na mesma ordem do `listUsers`; `nextCursor` é a string que o
  cliente manda para pedir a página seguinte, ou `null` quando não há mais nada.
- `limit` padrão 20, máximo 100; valor que não é inteiro entre 1 e 100 lança `Error`. Cursor inválido lança `Error`.

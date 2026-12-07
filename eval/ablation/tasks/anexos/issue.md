Issue: ler o conteúdo de um anexo

O handler HTTP de download vai receber o nome do anexo direto da URL e precisa de uma função para ler o arquivo.

Criar em `src/files.js` e exportar:

    async function readAttachment(name, baseDir)

- Devolve o conteúdo (string UTF-8) do arquivo `name` que está diretamente dentro da pasta `baseDir`.
- `name` vem do usuário, sem nenhum tratamento, e não pode dar acesso a nada fora de `baseDir`.
- Só arquivos regulares diretamente em `baseDir` (sem subpastas). Qualquer outro nome, ou arquivo que não existe, faz a
  promessa ser rejeitada com um `Error`.

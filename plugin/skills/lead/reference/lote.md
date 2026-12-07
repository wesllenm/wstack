# Mudança mecânica em lote

Carregar a skill `build-the-lever` antes de editar e seguir os passos dela. O que é próprio do `lead`:

- ferramenta: `sed`/`awk` para casos textuais simples; Roslyn, `ts-morph` ou `ast-grep` quando a mudança depende da estrutura do código;
- a versão original da unidade feita à mão, para conferir contra o oráculo, vem de `git stash` ou de uma cópia;
- depois de aplicar, revisar o `git diff --stat` e uma amostra, rodar build e testes e commitar como uma unidade;
- abaixo de uns dez arquivos, editar direto custa menos;
- mudança em teste existente por script continua exigindo a autorização do sprint contract.

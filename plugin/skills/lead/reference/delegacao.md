# Delegação: sprint contract, comandos e isolamento

Todo subagente parte de contexto zero. O prompt de delegação precisa conter escopo, arquivos, critérios, comando de verificação, exclusões, as skills a carregar, sempre pelo nome completo `<plugin>:<skill>` (as deste workflow são `wstack:<nome>`; as de plugin de fornecedor entram quando a tarefa tocar a API daquela área: por exemplo `dotnet-skills`, `dotnet-msbuild`, `dotnet-test`) e o caminho da pasta temporária da sessão. Precedência: projeto (`CLAUDE.md`, `.claude/rules/`), depois as skills de processo, por último as de plugin de fornecedor, só referência de API: nunca decidem framework de teste, estrutura, formato de erro nem revisão. Revisores não as carregam.

## Sprint contract

```text
ID:
Escopo:
Arquivos autorizados:
Critérios de aceitação:
Esboço da fatia (COMPLEXA e CRITICA): uso primeiro, depois as assinaturas derivadas dele
  uso: <como o chamador usa a fatia: a requisição e a resposta, o comando, a mensagem>
  assinaturas: <request, response, handler ou service, endpoint ou consumidor: tipos e métodos, corpos vazios>
Testes:
Testes existentes que podem ser alterados: nenhum | lista com motivo
Comando de verificação:
Exclusões:
Restrições das skills:
Pasta temporária da sessão: <caminho> (saídas de teste, conferência e scripts avulsos)
Destinos de documento: nenhum trocado | <padrão> = <destino do doc_* do risk.conf>, um por linha (o subagente não recebe o SessionStart)
Skills substituídas: nenhuma | wstack:<skill> -> <skill do projeto>, uma por linha (override do risk.conf)
Recursos que pode criar: nenhum | worktree, branch, container — e quem remove

Agente: wstack:<nome> | <nome> (o agente do projeto, com override do risk.conf)
Modelo:
Ferramentas permitidas:
```

**Esboço da fatia.** Em COMPLEXA e CRITICA o `lead` escreve o esboço antes do contrato: primeiro o uso (como o chamador usa a fatia, do ponto de vista de quem consome), depois os tipos e as assinaturas que saem dele, com corpos vazios que a implementação preenche. O `implementer` segue o esboço e sinaliza qualquer desvio no retorno (`desvio do esboço: <o quê> — por quê`), e a válvula de escape que deixou de usar do mesmo jeito (`válvula de escape: <qual> — por quê`), em vez de absorvê-lo em silêncio. Desvio que muda a assinatura pública ou o uso volta ao `lead` antes de seguir. Atrito que se repete na mesma área (o `iteration-guard` avisa) é sinal de esboço errado: descartá-lo e voltar ao plano, não remendar.

O subagente retorna resumo, arquivos, testes, decisões, desvios do esboço, blockers, resultado e a lista do que criou fora do diff; quando roda em worktree, também o caminho, a branch, o SHA de partida e os commits que fez.

Revisores nunca recebem a justificativa do implementer: só diff, contrato, critérios, resultados de teste e pontos de foco.

**Nova tentativa em subagente novo.** Quando o `implementer` volta com o comando de verificação vermelho, com blocker que o `lead` resolveu ou sem cumprir o contrato, a próxima tentativa vai para um subagente novo, não para o mesmo (nem por `SendMessage`). Ele recebe o sprint contract original e o relatório da falha: o que foi tentado, o comando e o trecho da saída que falhou, a suposição que caiu e o que não repetir; nunca o transcript da tentativa anterior. O diff dela fica na árvore só se o relatório disser o que nele vale; senão, desfazer antes. Retomar o mesmo subagente só quando o estado dele (worktree com mudança não commitada) for caro de mover. A terceira tentativa sem progresso é interrupção (núcleo, Interrupções), e antes dela vem a skill `attack-the-premise`. Rodada de correção da revisão segue a mesma regra (`revisao.md`, etapa 4).

**Subagente em segundo plano: registro, prazo e efeito.** Ao lançar um subagente em segundo plano, gravar na hora uma linha na seção Subagentes do `.claude/SESSION.md`: o id que a ferramenta devolveu, o agente e o ID do contrato, a pasta de trabalho, o início (UTC), o prazo e o efeito esperado. O efeito é o que ele deixa quando trabalha, nunca o texto de status dele ("ainda trabalhando" não conta):
- quem escreve num worktree próprio: `bash <plugin>/scripts/efeito.sh <pasta> <prazo>` (último commit ou arquivo alterado), prazo padrão 30 minutos sem efeito;
- quem só lê (revisores, `planner`, `explore`) ou escreve na mesma pasta do `lead` (o efeito misturaria os dois): só o prazo desde o início, padrão 60 minutos.

A conferência roda sempre que o `lead` volta a esperar por ele: depois da notificação de outro subagente, ao fim de uma espera e antes de começar outra. Saída 4 do `efeito.sh`, ou prazo vencido sem retorno, é parado: parar o subagente pela ferramenta de parar tarefa com o id da linha, marcar a linha com `parado: <idade> sem efeito (<fonte>)` e seguir a Nova tentativa em subagente novo, com o contrato e um relatório que diz que ele parou sem efeito e o que ficou na pasta. Segunda parada do mesmo contrato não ganha terceira tentativa: vai para o desenvolvedor com as duas linhas. Quando o subagente volta, a linha fecha com `voltou: <resultado>`.

**Comandos sem pedido de permissão.** Valem para o `lead` e todo sprint contract: ler com Read, Grep e Glob (`cat`, `head` e `grep` simples passam; outro comando que cite a própria `.claude/` ou as pastas `plugins`, `hooks`, `settings`, `risk.conf`, `scripts` e `cloud` dela faz o `path-guard` pedir); escrever com Edit e Write (`>` em arquivo do repositório faz o `redirect-guard` pedir); build, teste, script do harness e `git push` sozinhos na chamada, na forma fechada, sem prefixo (`cd <raiz> &&`, `S=...;`, `timeout N`, `for`), porque `dotnet-allow`, `path-guard` e `push-guard` só liberam o comando inteiro. Saída para arquivo na pasta temporária, com o caminho absoluto por extenso (`> <arquivo> 2>&1`; o `redirect-guard` não expande variável, então `> $S/x` pede), lida na chamada seguinte. É a causa mais comum de pedido (15 de 25 numa sessão, de subagentes com `S=...;`); o contrato não afrouxa a regra do `CLAUDE.md`.

Subagente com `isolation: worktree` nasce do HEAD commitado e não leva mudança não commitada. Usar isolamento só quando o que ele precisa já está commitado (unidade anterior fechada pela skill `commit`); se depende de mudança em curso, delegar sem isolamento. Nunca commitar só para delegar: o commit sairia antes dos gates e sumiria da classificação e do despacho, que comparam com o HEAD. O SHA de partida vai no sprint contract e o subagente o confere antes de editar (divergência é blocker, não ajuste). A worktree é removida automaticamente só se não houver mudanças. Quando houver, o `lead` integra o resultado e remove a worktree e a branch dela na limpeza.

Para tarefas independentes entre si, sugerir ao desenvolvedor abrir uma segunda sessão do `claude` numa worktree separada (`git worktree add`), em vez de enfileirar no mesmo `lead`. Cada sessão tem o próprio `session_id`, a própria base em `.claude/.session/` e os próprios gates; a única coisa compartilhada é o repositório, então as duas não devem tocar os mesmos arquivos.

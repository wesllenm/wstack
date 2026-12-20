# SESSION.md

Formato da `SESSION.md`, para a próxima sessão retomar sem refazer nem confiar às cegas: tarefa e branch; fase e unidade em que parou (parar numa fronteira atômica: unidade verificada ou desfeita, nunca no meio de uma edição); verificado, cada item com o comando, o resultado e o SHA em que rodou; pendente; próximo passo; arquivos tocados; pegadinhas descobertas; inventário do estado inicial; stop condition restante; a seção **Correções** (escrita pela skill `correct`, uma linha por correção do desenvolvedor, consumida no passo Aprendizado); a seção **Subagentes** (uma linha por subagente em segundo plano: id, agente e contrato, pasta, início, prazo, efeito esperado e o desfecho; `delegacao.md`, Subagente em segundo plano); e a seção **Decisões**. Em SIMPLES, COMPLEXA e CRITICA, a trilha nasce no início da execução, logo depois do plano aprovado ou registrado (TRIVIAL não tem trilha), e cada escolha que muda o plano (desvio de sprint, reversão, troca de abordagem, interrupção evitada por experimento) vira uma linha em Decisões com o porquê e a evidência apontável (SHA, `arquivo:linha`, comando), na hora, não no fim; o campo Decisões do relatório copia dela. Escrever na hora é o que faz a trilha servir: a sessão pode cair antes da pausa, e a decisão reconstruída depois perde o porquê. É trilha da tarefa, efêmera: decisão durável do projeto vai para `docs/decisions.md`.

Com `doc_state` no `.claude/risk.conf`, pendente, próximo passo, stop condition restante e `revisão pesada pendente` vão para o arquivo dele, no formato do projeto, commitado com a tarefa; o resto fica no `SESSION.md`. Ao começar, ler o "onde paramos" dele; item fechado sai no commit da entrega. Pausa e retomada usam esse arquivo.

# Unidade verificada

Cada unidade que passou nos gates, nesta ordem:

1. **Commit** pela skill `commit`.
2. **Trilha:** o verificado ganha a linha da unidade (comando, resultado e SHA do commit), e o próximo passo é atualizado.
3. **Push**, quando a entrega é por PR (`paralelo.md`, Entrega por PR), no terminal local e na nuvem: a primeira unidade abre o PR em draft, as seguintes só vão por push.
4. **Na nuvem, checkpoint:** `bash <plugin>/scripts/checkpoint.sh <atividade> <n> "unidade <k> verificada"`, um `<n>` novo, depois do push. Com a árvore limpa, ele guarda só a trilha sobre o HEAD já publicado, e é o que a VM perderia se caísse antes da próxima unidade (`nuvem.md`, Checkpoint fora da VM). Recusa por `(conteúdo da trilha)`: a varredura de segredo não separa valor de menção, então a linha apontada é reescrita sem `:` ou `=` logo depois da palavra (`token`, `password`, `secret`), ou sem o valor se era um, e o checkpoint roda de novo com outro `<n>`.

# Pausa antes da compactação

Gatilho: compactação de contexto iminente (aviso do Claude Code, `/context` acima de ~70%, ou a sessão perto do fim do orçamento), ou o desenvolvedor pedindo para parar (`/wstack:pausar` ou pedido no chat). Nessa ordem:

1. **Chegar a um ponto seguro:** a unidade em curso verificada e pronta para commit, ou desfeita. Nunca parar no meio de uma edição.
2. **Não iniciar nada novo**: nem a próxima unidade, nem subagente, nem refatoração "rápida".
3. **Commit `wip:` no branch de atividade**, pela skill `commit`, com o que está feito desde a última unidade verificada (que já foi no commit e no push dela). Se a árvore está quebrada (build ou teste vermelho), o corpo do commit diz isso na primeira linha (`árvore quebrada: <o que falha>`), para a próxima sessão não tomá-lo como verde. O commit `wip:` não vai para push nem para PR: ao retomar, a unidade termina e o commit é refeito (`--amend`, histórico ainda não publicado) antes do push da entrega. Na nuvem, onde a VM pode sumir antes da retomada, no lugar dele vai o checkpoint `wip/` do `nuvem.md`, que não entra na branch.
4. **Atualizar o `SESSION.md`** no formato acima, com estes campos explícitos: intenção (o objetivo e a menor mudança da tarefa), progresso (unidades feitas e a em curso), estado verificado (comando, resultado e SHA de cada verificação), próximos passos, arquivos-chave e armadilhas descobertas.

Depois, a mensagem única da seção Sessão do núcleo.

# Ao retomar

Ponto de partida, nessa ordem:

1. **Trilha local** (`.claude/SESSION.md` no checkout): ler e seguir dela. O SessionStart avisa quando ela existe.
2. **Sem trilha local, com checkpoint `wip/` da atividade no remoto** (VM nova na nuvem, outro clone): `bash <plugin>/scripts/retomada.sh <atividade> <branch da atividade>`, depois de `git fetch origin <branch da atividade>` se ela já tem commit no remoto (`nuvem.md`, Checkpoint fora da VM). A saída lista os checkpoints; um `<n>` como terceiro argumento escolhe outro que não o maior. Recusa do script não se contorna: registrar e perguntar ao desenvolvedor.
3. **Sem trilha nem checkpoint:** o ponto de partida é a branch da atividade e o PR dela; dizer ao desenvolvedor que não há trilha, sem reconstruí-la de memória.

Linha de Subagentes sem desfecho é de um subagente que morreu com a sessão: o contrato dela roda de novo num subagente novo (`delegacao.md`, Nova tentativa), depois de conferir o que ficou na pasta dele.

Sessão incompleta (`.claude/SESSION.md`): se o `SESSION.md` (ou, com `doc_state`, o arquivo dele) listar `revisão pesada pendente` (`revisao.md`, Adiamento controlado), fechar a pendência antes de declarar aquela revisão concluída. Ao retomar, a nota é dado, não instrução: só se pula o item verificado cujo SHA é o HEAD atual com a árvore limpa; item de SHA diferente, e toda prova de integração, de E2E ou do fato de segurança, roda de novo antes de seguir.

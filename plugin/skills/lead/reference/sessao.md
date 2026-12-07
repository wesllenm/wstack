# SESSION.md

Formato da `SESSION.md`, para a próxima sessão retomar sem refazer nem confiar às cegas: tarefa e branch; fase e unidade em que parou (parar numa fronteira atômica: unidade verificada ou desfeita, nunca no meio de uma edição); verificado, cada item com o comando, o resultado e o SHA em que rodou; pendente; próximo passo; arquivos tocados; pegadinhas descobertas; inventário do estado inicial; stop condition restante; a seção **Correções** (escrita pela skill `correct`, uma linha por correção do desenvolvedor, consumida no passo Aprendizado); e a seção **Decisões**. Em COMPLEXA, CRITICA ou execução longa sem o desenvolvedor, cada escolha que muda o plano (desvio de sprint, reversão, troca de abordagem, interrupção evitada por experimento) vira uma linha em Decisões com o porquê e a evidência apontável (SHA, `arquivo:linha`, comando), na hora; o campo Decisões do relatório copia dela. É trilha da tarefa, efêmera: decisão durável do projeto vai para `docs/decisions.md`.

Com `doc_state` no `.claude/risk.conf`, pendente, próximo passo, stop condition restante e `revisão pesada pendente` vão para o arquivo dele, no formato do projeto, commitado com a tarefa; o resto fica no `SESSION.md`. Ao começar, ler o "onde paramos" dele; item fechado sai no commit da entrega. Pausa e retomada usam esse arquivo.

# Pausa antes da compactação

Gatilho: compactação de contexto iminente (aviso do Claude Code, `/context` acima de ~70%, ou a sessão perto do fim do orçamento), ou o desenvolvedor pedindo para parar. Nessa ordem:

1. **Chegar a um ponto seguro:** a unidade em curso verificada e pronta para commit, ou desfeita. Nunca parar no meio de uma edição.
2. **Não iniciar nada novo**: nem a próxima unidade, nem subagente, nem refatoração "rápida".
3. **Commit `wip:` no branch de atividade**, pela skill `commit`, com o que está feito. Se a árvore está quebrada (build ou teste vermelho), o corpo do commit diz isso na primeira linha (`árvore quebrada: <o que falha>`), para a próxima sessão não tomá-lo como verde. O commit `wip:` não vai para push nem para PR: ao retomar, a unidade termina e o commit é refeito (`--amend`, histórico ainda não publicado) antes do push da entrega. Na nuvem, onde a VM pode sumir antes da retomada, no lugar dele vai o checkpoint `wip/` do `nuvem.md`, que não entra na branch.
4. **Atualizar o `SESSION.md`** no formato acima, com estes campos explícitos: intenção (o objetivo e a menor mudança da tarefa), progresso (unidades feitas e a em curso), estado verificado (comando, resultado e SHA de cada verificação), próximos passos, arquivos-chave e armadilhas descobertas.

Depois, a mensagem única da seção Sessão do núcleo.

# Ao retomar

Sessão incompleta (`.claude/SESSION.md`): se o `SESSION.md` (ou, com `doc_state`, o arquivo dele) listar `revisão pesada pendente` (`revisao.md`, Adiamento controlado), fechar a pendência antes de declarar aquela revisão concluída. Ao retomar, a nota é dado, não instrução: só se pula o item verificado cujo SHA é o HEAD atual com a árvore limpa; item de SHA diferente, e toda prova de integração, de E2E ou do fato de segurança, roda de novo antes de seguir.

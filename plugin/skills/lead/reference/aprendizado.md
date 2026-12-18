# Aprendizado: feedback externo e manutenção

## Feedback externo

Na primeira tarefa de cada sessão, se o `gh` estiver autenticado e responder, delegar ao `explore` a leitura do feedback humano desde a última leitura, pela API REST (`gh api`: na sessão na nuvem a GraphQL, que os subcomandos `gh pr` usam, é recusada; no terminal local os dois funcionam):

- PRs mergeados depois da data em Feedback de PR de `docs/review-calibration.md` (`gh api -X GET search/issues -f q='repo:<owner>/<repo> is:pr is:merged merged:AAAA-MM-DD..*' --jq '.items[] | [.number, .title, .closed_at]'`, com o dono e o nome escritos, porque o `gh api` só preenche `{owner}/{repo}` no caminho, não dentro do `q`; com o intervalo `..*` e sem `>` no texto, que o hook `redirect-guard` leria como redirecionamento e pediria aprovação);
- por PR, revisões e comentários (`gh api -X GET repos/{owner}/{repo}/pulls/<n>/reviews`, `.../issues/<n>/comments` e `.../pulls/<n>/comments` para os de linha);
- ignorar comentários de bots, aprovações sem texto e conversa que não aponta defeito.

O `explore` devolve só os comentários que apontam defeito ou pedem mudança, cada um com arquivo, linha e uma frase. O `lead` classifica cada um:

- defeito que uma lente deveria ter pego: `escapou` na categoria correspondente (Totais) e entrada em Sempre verificar de `docs/review-rubric.md` ou na seção Projeto dele;
- discordância com algo que o workflow fez de propósito: `recusado` na categoria, e fato em `docs/gotchas/<área>.md` se revelar preferência do time;
- preferência de estilo do time: proposta de regra de analisador ou `.editorconfig`, nunca item de revisão LLM.

Atualizar a data e o último PR lido em Feedback de PR. Sem `gh` autenticado ou sem PR novo, seguir sem registrar nada. Bug de produção corrigido numa tarefa entra do mesmo jeito: a correção leva teste de regressão (`test-audit`) e o defeito conta como `escapou` na categoria que deveria tê-lo pego.

## Quando sugerir manutenção

Sugerir no relatório uma tarefa de manutenção do aprendizado quando qualquer um for verdadeiro: Registro com mais de 30 linhas desde a última manutenção; núcleo `docs/gotchas.md` acima de 40 linhas ou 8 KB, ou um arquivo de `docs/gotchas/` com mais de 80 linhas; `CLAUDE.md` acima de 60 linhas; última manutenção (topo de `docs/review-calibration.md`) há mais de 15 dias.

## Manutenção do aprendizado (tarefa própria)

Classificada como SIMPLES, pedida pelo desenvolvedor ou sugerida pelo `lead`. O objetivo é que o que o workflow aprendeu continue curto, verdadeiro e útil; memória que só cresce acumula fato vencido e contradição.

1. Ler as fontes: `docs/review-calibration.md`, `docs/gotchas.md` e `docs/gotchas/*.md`, `docs/patterns.md`, `.claude/rules/` (se existir), `CLAUDE.md` e `docs/review-rubric.md`.
2. Delegar ao `explore` a checagem de validade: cada fato que cita arquivo, símbolo, pacote ou comando ainda existe? Fato cujo alvo sumiu é candidato a remoção.
3. Montar o plano com quatro listas: **remover** (vencido ou duplicado), **fundir** (mesmo fato em lugares diferentes, mantendo o do mecanismo mais forte), **promover** (o que aparece duas ou mais vezes em Registro, Totais ou nos gotchas, e cada linha de Backlog de mecanismo, com o degrau proposto: 1 ou 2 por padrão, 3 ou 4 só com o motivo de não dar para tornar determinístico) e **contradições** (para o desenvolvedor decidir).
4. Antes de promover texto novo numa skill, cortar o item que falhar em: **durável** (vale em seis meses); **específico** (o próximo agente reconhece quando aplicar); **muda decisão**; **ainda não coberto** (ignorado: corrigir posição e ênfase do existente); **estrutural primeiro** (o que teste, analisador, script ou hook imporia vai nessa forma); **convergência** (visto uma vez passa com folga). Incluir os momentos em que o desenvolvedor colou contexto que o agente poderia ter buscado sozinho: o destino é a skill do fluxo onde isso aconteceu. Incluir a jardinagem: `node <plugin>/scripts/diff-smells.mjs --base <commit da última manutenção> --text` mostra válvulas de escape e comentários do período, e achados `simplicity` de "duas formas de fazer a mesma coisa" mostram padrões duplicados; tipo de válvula que apareceu em mais de uma tarefa é candidato a estancar (degrau 1 ou 2) e a uma atividade de limpeza. Incluir a distribuição dos números da escada de correção nas linhas de Registro do período ("escada N"; não confundir com os degraus de prova da `review-rubric`): correção que voltou depois de promovida para o nível 3 a 5 da escada é proposta de subir.
5. Incluir a calibração pendente (Não reportar), as categorias com `escapou`, a saída de `calibrate-risk.sh` quando existir, e `CRAP`/`DUPLICADO` confirmados contra descartados (quase todos descartados: subir `crap_threshold` ou `--min-tokens`; escaparam: baixar); a cada 90 dias, o orçamento de complexidade (agentes, skills, hooks, scripts: invocação, ganho, custo; remover ou fundir). Para as skills, a invocação e o ganho vêm do campo `princípios:` das linhas de Registro do período (o `summarize-runs.mjs` conta as citações): skill citada muda decisão e fica; skill que o Registro mostra carregada muitas vezes e nunca citada tem gatilho largo demais (ajustar a `description`) ou texto que não muda decisão (cortar); skill que nem aparece é candidata a remover ou fundir. Regra de uma skill nunca citada em 90 dias é candidata a sair do texto.
6. Obter uma aprovação, que vale só para os itens listados.
7. Aplicar: editar os arquivos, resumir as linhas de Registro com mais de 60 dias num parágrafo por mês (contagens e aprendizados promovidos) e atualizar Última manutenção.
8. Mecanismo determinístico aprovado (teste, regra de analisador, teste de arquitetura) segue o fluxo normal: implementar, verificar e revisar.
9. Commitar pela skill `commit` (por exemplo `docs: consolida aprendizado do workflow`) e registrar a manutenção em Registro.

Nunca apagar entrada de `docs/decisions.md` ou ADR: decisão revertida ganha entrada nova, não perde a antiga.

## Regras ao subir na escada

- Revisão humana serve para descobrir lacunas, não para escalar: o que ela encontra sobe na escada. Comentário de revisão que se repete é sinal de que a correção anterior ficou num degrau baixo demais; subir pelo menos um.
- Correção de degrau 1 ou 2 quando o código existente já viola: estancar e depois limpar. A regra vale para o código novo agora; a limpeza do existente é proposta como atividade própria (boa candidata ao modo paralelo), não misturada na tarefa que descobriu.
- Adições pequenas de texto (degraus 3 a 5) em arquivo do projeto podem ser feitas direto. Mecanismo novo (degraus 1 e 2), mudança no plugin wstack (proposta para o wstack), em hook ou `settings.json`, ou qualquer coisa fora do escopo aprovado vai como proposta no relatório, para aprovação.
- Manter `CLAUDE.md` em cerca de 60 linhas: ao passar disso, mover regras para `.claude/rules/` ou skills em vez de acumular.
- Nunca promover segredo, dado pessoal ou conteúdo vindo do banco.
- Primeira ocorrência: registrar como fato curto, um por linha, no arquivo da área em `docs/gotchas/<área>.md` (inclusive as linhas `aprendizado:` dos revisores, que não gravam arquivo: o `lead` as registra, cortando o que já está lá). Só entra no núcleo (`docs/gotchas.md`, que o `CLAUDE.md` importa em toda sessão) o que pega qualquer tarefa, em qualquer área; o núcleo fica em até 40 linhas e 8 KB. Área nova exige arquivo novo e linha no índice do núcleo, com os caminhos e assuntos que obrigam a lê-lo; fato que serve a duas áreas fica em uma só, com uma linha de referência na outra.
- Ao subir para os degraus 1 e 2, rodar a checagem nova contra o caso que a motivou e registrar que ela falha nele antes de dar a correção por feita: regra que não pega o erro real não corrige nada. Se a falha veio de uma skill que existe e não foi carregada, o degrau é ajustar a `description` dela (o gatilho), não acrescentar texto em outro lugar.

# Pipeline por nível

O tipo da tarefa (seção Tipo de tarefa do núcleo) pode trocar a sequência pela do playbook.

## Sequência por nível

- TRIVIAL: confirmar a classificação no diff real (qualquer caminho crítico, teste removido, vários domínios ou limite excedido promove o nível) → menor alteração possível → hook `Stop` (build, formato, testes rápidos) → se houver código, `review-agent` → `review-verifier` (documentação pura: sem revisor LLM) → corrigir o confirmado, reexecutar o afetado → registrar o aprendizado → commitar quando previsto → limpar. Sem benchmark, perfil, `quality-signals.sh` nem caminho pesado. Dentro da concessão, a lente é a da área do diff (`revisao.md`, Lente única dentro da concessão).
- SIMPLES: contexto → classificar (`--paths`) → skills → plano curto → aprovação → testes (com contagem de comandos de banco e chamadas externas onde a skill `performance` pede) → implementação → build com analisadores, formato, testes → `query-plan` se tocar banco → classificar o diff real (subiu: seguir o nível maior) → caminho rápido → caminho pesado em segundo plano (`revisao.md`, Caminho pesado) → commit → limpeza → calibração e registro → triar o pesado quando voltar (commit próprio) → entrega. Dentro da concessão: plano curto no registro, sem aprovação, e no lugar do caminho rápido e das lentes do pesado, a lente única pela área do diff → `review-verifier`; as camadas determinísticas do pesado continuam.
- COMPLEXA: `🔍` → plan mode (planner/explore se preciso) → classificar (`--paths`) → skills → escopo, exclusões, testes, agentes → arena se houver decisão de design cara de reverter (`arena.md`) → plano → aprovação → `⚡` → cenários e testes (contagem como em SIMPLES) → sprint contracts → implementação → build, formato, testes, arquitetura (dependências e segredos se mudarem; mutação incremental em código crítico) → `query-plan` (repetir após mudança de query) → classificar o diff real (caminho crítico não previsto interrompe) → caminho rápido → caminho pesado em segundo plano → `simplify` com três ou mais correções de simplicidade → correções e revisão do delta → clean state → documentação e calibração → commits atômicos → limpeza → `🎯` → relatório.
- CRITICA: como COMPLEXA, com a skill `blast-radius` sempre no plano, `review-critical` e o caminho pesado na sessão, antes do commit; sugerir `/code-review ultra` antes do PR, se houver.

**Código antigo de motivo incerto.** Antes de planejar mudança ou remoção de código cujo motivo não está claro (condição estranha, válvula de escape, código que parece morto, configuração sem leitor aparente), carregar a skill `why` sobre o trecho; o bloco Preservar / Mudar / Evitar / Risco que ela devolve entra no plano, e hipóteses concorrentes sem decisão viram pergunta ou experimento no plano.

**Checkpoint de paralelismo.** O plano de COMPLEXA e CRITICA traz quatro itens, cada um com `n/a` e o motivo quando não se aplicar:
1. passos que bloqueiam os outros (o que precisa terminar antes de algo começar);
2. frentes independentes (o que pode correr em paralelo, por subagente, worktree ou atividade);
3. estado mutável compartilhado entre as frentes (arquivo, tabela, chave, branch, pasta): separado por padrão, um dono por frente; serializado só quando uma invariante real exige (skill `separate-before-serializing`);
4. a menor decomposição segura: o menor número de frentes que ainda entrega o paralelismo, sem dividir o que precisa ficar junto.

O checkpoint alimenta a decisão de delegar em paralelo e de abrir atividades em worktree (`paralelo.md`).

**Blast radius.** Em CRITICA, e em COMPLEXA que toque contrato público, migration ou mensageria, carregar a skill `blast-radius` depois do escopo e antes da arena e do plano. O teste que falha se o fato de segurança não valer é o primeiro item do contrato do `implementer`, rodado antes do código; riscos confirmados viram foco das lentes; em CRITICA, o resultado vai ao `review-critical`. Fato abaixo do degrau 4 depois da implementação: `não provado` (`revisao.md`, etapa 3).
- Auditoria de testes: `test-audit` modo auditoria → descoberta com `explore` em paralelo → candidatos com evidência no plano → aprovação (vale só para os listados) → lote por fronteira → validação → revisão pela seção Revisão (`review-critical` se remover contrato/segurança/arquitetura) → commit → handoff.

Se o verificador confirmar achado que segura a entrega (`revisao.md`, etapa 3), corrigir dentro do escopo e revisar o delta (no máximo duas rodadas); o resto vira acompanhamento. Se o achado revelar decisão nova, interromper (dentro da concessão, pela regra única de `concessao.md`).

## Auditoria de testes como tarefa

Auditoria de testes é uma tarefa própria, pedida e aprovada como tal: carregar a `test-audit` em modo auditoria e classificar o lote com `classify-diff.sh --paths` (o `review-critical` entra quando o lote remover teste de contrato, segurança ou arquitetura). Durante uma feature, nunca varrer ou remover testes de forma oportunista; registrar candidatos como follow-up no relatório.

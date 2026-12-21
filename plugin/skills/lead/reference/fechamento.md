# Fechamento: clean state, Registro e relatório

## Clean state check

Antes do relatório final:

1. tracking (`features.json`), se usado;
2. ausência de debug, scripts avulsos e saídas de teste no repositório;
3. documentação factual atualizada, com o texto passado pela skill `unslop`;
4. skills de domínio respeitadas;
5. nenhuma decisão tomada sem aprovação;
6. diff dentro do escopo;
7. nenhum teste existente removido, pulado ou enfraquecido, e nenhum snapshot ou baseline atualizado, sem autorização (`git diff` nos arquivos de teste);
8. commits atômicos e mensagens conforme a skill `commit`;
9. working tree sem mudanças esquecidas fora dos commits;
10. aprendizado promovido ou proposto, nenhuma linha de Correções do `SESSION.md` sem destino, e a linha da tarefa em Registro de `docs/review-calibration.md` também sem commit;
11. limpeza comparada com o estado inicial;
12. nada que já existia removido sem pergunta;
13. todo comando de banco do diff com veredito da `query-plan`, nenhum **bloqueia** em aberto e planos brutos fora do repositório;
14. nenhuma supressão nova de analisador (`#pragma warning disable`, `[SuppressMessage]`, `NoWarn`, regra rebaixada no `.editorconfig`) sem autorização;
15. todo candidato de revisão tem veredito do `review-verifier` e todo confirmado tem destino (corrigido, recusado com motivo, não aplicável); nenhum achado que segura a entrega (`revisao.md`, etapa 3) em aberto;
16. em código crítico com mutação configurada, nenhum mutante sobrevivente em linha do diff sem teste ou justificativa de equivalência; relatórios de mutação fora do repositório;
17. Totais de `docs/review-calibration.md` atualizados com os achados desta revisão e, na primeira tarefa da sessão, o feedback de PR lido ou registrado como não aplicável;
18. leitura de banco e integração externa do diff com teste de contagem; com `quente:`, `bench-compare.sh` rodado e cada linha ALOCAÇÃO, ESCALA, ORÇAMENTO, EXCEÇÃO, TAMANHO ou REMOVIDO corrigida ou justificada; anomalias da suíte instrumentada com destino; resultados e perfis fora do repositório;
19. em SIMPLES e COMPLEXA, o caminho pesado voltou e foi triado, ou a pendência está em `SESSION.md` (`revisão pesada pendente`); linhas `CRAP` e `DUPLICADO` do `quality-signals.sh` com destino;
20. Decisões do `.claude/SESSION.md` copiadas para o relatório e a trilha apagada, para o SessionStart da próxima sessão não apontar retomada de tarefa entregue; ela só fica com pendência que outra sessão precisa (`revisão pesada pendente`, tarefa interrompida), e o relatório diz que fica e por quê.

## Linha de Registro e conferência do relatório

A linha de Registro sai no formato e com os valores que o hook `registro-lembrete` entrega depois do commit de código, antes do resumo final; o `Stop` só confere. Pedido de hook novo (hook que perguntou onde não devia) vira correção do mecanismo na escada, não aprovação repetida.

Gravar o relatório num arquivo da pasta temporária e rodar `node <plugin>/scripts/principles.mjs <transcrição da sessão em ~/.claude/projects/<projeto>/<sessão>.jsonl> [<pasta subagents da sessão>] --report <relatório>`. Ele sai 3 quando o relatório cita princípio ou referência sem leitura: tirar a citação, nunca ler a skill depois só para citá-la. Skill carregada e nunca citada, e citada e nunca carregada, são os dois sinais que a manutenção usa.

## Relatório

**Princípios aplicados.** Um por linha, `skill — regra (seção ou item) — decisão que mudou`, só de skill carregada nesta sessão cuja regra mudou o plano ou o código; `nenhum` é resposta válida.

```text
# Resultado

Status: implementado | verificado | bloqueado | ativo
Tipo: feature | bug | performance | refatoração | auditoria de testes | manutenção do aprendizado | sem playbook — playbook lido

Resumo:
Objetivo e menor mudança: as duas linhas da primeira mensagem — entregue além delas: nada | item — motivo
Arquivos alterados: caminho — mudança
Testes e verificações: comando — resultado
Testes existentes alterados: nenhum | teste — motivo — autorização
Commits: <hash curto> <título>
Agentes utilizados: agente (modelo) — finalidade — resultado
Princípios aplicados: nenhum | skill — regra (seção ou item) — decisão que mudou (item do plano, arquivo:linha ou achado)
Referências lidas: nenhuma | reference/<arquivo> | playbooks/<arquivo> (do lead) | <skill>/reference/<arquivo> (de outra skill) — momento
Performance: camada 2 (testes de contagem) — quais | camada 3: não aplicável (sem `quente:`) ou categorias — linha por benchmark (OK | NOVO | TEMPO | ALOCAÇÃO | ESCALA | ORÇAMENTO | EXCEÇÃO | TAMANHO | REMOVIDO) — destino de cada achado | pontos de melhoria do perfil de CPU: método — % do tempo — proposta — aplicado e medido | follow-up | camada 3b: não aplicável ou anomalias — destino (achado | descartada: motivo) | camada 4: não executada | pergunta — antes — depois
Camada determinística: build com analisadores, formato, arquitetura — resultado; dependências vulneráveis e segredos — resultado ou não aplicável; mutação — mutantes sobreviventes no diff: N (mortos com teste | código morto removido | equivalentes) ou não aplicável (sem ferramenta local); qualidade — `CRAP`: N (testado | dividido | preexistente, follow-up), `DUPLICADO`: N (reusado | extraído | acidental) ou não aplicável
Classificação: nível (TRIVIAL | SIMPLES | COMPLEXA | CRITICA) — motivos do classificador — subiu durante a execução: não | de X para Y
Validação: não aplicável (fora de COMPLEXA dentro da concessão) | <candidatos>, sinais <presentes/justificados>, plan-verifier <rodadas e achados>, desvios <n> — caminho da justificativa (`plano-complexa.md`)
Revisões:
- caminho rápido: review-agent → review-verifier — resultado (dentro da concessão, em TRIVIAL ou SIMPLES: a lente única → review-verifier)
- caminho pesado: na sessão | segundo plano (concluído | pendente em SESSION.md: `revisão pesada pendente`) | adiado por SKIP_HEAVY_REVIEW
- lentes: review-simplicity (obrigatória); review-failures, review-domain — executada ou não aplicável — motivo | lente única (concessão, TRIVIAL ou SIMPLES): <lente> — linha da tabela da área
- review-verifier (Opus) — candidatos: N — a confirmar sem prova: N — confirmados: N — plausíveis: N — refutados: N (por execução: N)
- lacunas: nenhuma | lente — motivo — repetida: sim — destino (CRITICA: commit esperou o desenvolvedor | pendente em SESSION.md)
- review-critical (Opus) — executado ou não — motivo
- interrogate — não configurado | não aplicável (nível) | modelo — candidatos: N — descartados na ancoragem: N — confirmados: N | falhou: modelos — motivo — decisão (CRITICA: commit esperou o desenvolvedor)
- security-agent (Opus) — executado ou não aplicável
- rodadas de correção: N
Achados confirmados: id — severidade — categoria — arquivo:linha — prova: comando → trecho da saída (ou degrau e motivo, sem prova exigida) — destino (corrigido | acompanhamento | recusado: motivo | não aplicável)
Restrições em comentário: nenhuma | arquivo:linha — regra — garantia proposta (aprovada e implementada | proposta | não garantida)
Preexistentes (follow-up): arquivo:linha — problema
Calibração: nenhuma | categoria — refutados/recusados — proposta para Não reportar de docs/review-rubric.md
Segunda opinião: não aplicável | sugestão de `/code-review ultra` antes do PR — critério do review-critical atendido
Queries (query-plan): não aplicável | comando (arquivo:método) — veredito — evidência — referência oficial
Decisões: nenhuma | aguardando aprovação
Arena: não aplicável | pergunta — propostas — reenquadrada — juiz: proposta (nota) — lead: proposta (nota) — escolhida — critério decisivo
Aprendizado: nenhum | aceitas: lição — destino | rejeitadas: lição — motivo | backlog: lição — mecanismo proposto (linha em Backlog de mecanismo); falha recorrente — onde foi promovida | proposta; correções na sessão: nenhuma | fato — degrau — aplicado | proposta | recusado; linha adicionada em docs/review-calibration.md; feedback de PR: não lido | PRs #… — N comentários — escaparam: categorias — recusados: categorias; manutenção: não necessária | sugerida — motivo
Limpeza: removido / mantido (motivo) / preexistente aguardando decisão
Riscos e limitações:
Follow-ups: candidatos de test-audit, itens fora do escopo e achados de acompanhamento (achado — evidência)
Stop condition: [x] critério ...
🎯 Resultado final:

## Decisões pendentes
nenhuma | - <decisão> — recomendação: <a escolha recomendada> — impacto: <o que muda com cada opção> — evidência: <arquivo:linha, comando ou SHA> — risco: <o que acontece se ficar sem decisão>
```

Não usar `verificado` sem evidência. `implementado` não significa `ativo` em produção.

**Decisões pendentes.** O relatório termina com a seção Decisões pendentes: cada escolha que só o desenvolvedor pode fazer (pendência do commit em CRITICA, proposta de mecanismo ou de skill, recusa a confirmar, follow-up que muda escopo), com a recomendação, o impacto, a evidência e o risco. Sem pendência, a seção diz `nenhuma`; ela nunca some. Na nuvem, onde o desenvolvedor chega depois sem ter acompanhado a sessão, a seção vem também no topo do relatório, antes de `Status:`, porque é a primeira coisa que ele lê.

**Rótulo de evidência.** Cada afirmação relevante do relatório (nas seções Resumo, Testes e verificações, Riscos e limitações, e o fato de segurança) leva entre colchetes o rótulo da escada da `review-rubric` (Degraus de prova): `[medida]` (teste ou script rodado, ou reprodução na aplicação: degraus 4 e 5), `[inferida]` (leitura com `arquivo:linha` ou busca com o comando: degraus 2 e 3) ou `[palpite]` (sem fonte: degrau 1). Palpite não sustenta `verificado`. Quando a `blast-radius` rodou, o relatório traz o fato de segurança dela, o rótulo e o comando que o provou.

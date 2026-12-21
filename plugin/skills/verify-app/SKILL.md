---
name: verify-app
description: >
  Cria e mantém a skill verify-<app> de um projeto que adotou o wstack: a receita que sobe a aplicação e prova
  comportamento pela superfície real, e o mapa de features dela. Modo criar: gera .claude/skills/verify-<app>/ depois
  do bootstrap (aplicação nova, ou bootstrap feito sem --app), com o mapa a partir do feature_surface do risk.conf.
  Modo manter: atualiza o mapa a partir do commit que o aviso do map-staleness.mjs cita. Carregar quando o desenvolvedor
  chamar /wstack:verify-app, quando o SessionStart avisar que o mapa pode estar desatualizado, ou quando uma tarefa
  precisar provar comportamento e o projeto não tiver a verify-<app>.
argument-hint: "criar <app> | manter <app>"
---

# verify-app

Duas operações sobre a `.claude/skills/verify-<app>/` do projeto. Nenhuma mexe no código do produto: bug encontrado ao
dirigir a aplicação vai para o relatório. `<app>` é o nome da skill sem o `verify-`: minúsculas, dígitos e hífen.

## Criar

Para o projeto que já adotou o wstack (`.claude/risk.conf` existe) e tem aplicação para subir localmente. No projeto
sem o wstack, o caminho é o `/wstack:bootstrap`, que gera a mesma skill com `--app`.

1. Esqueleto: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/bootstrap.sh --app <app> --so-app`. Grava só
   `.claude/skills/verify-<app>/` a partir do modelo, nunca sobrescreve: arquivo que existe sai como `existe:` (código 1),
   e então o caminho é o modo manter, não uma skill nova.
2. Candidatos a feature: `node ${CLAUDE_PLUGIN_ROOT}/scripts/map-staleness.mjs --superficie` lista os arquivos
   rastreados da superfície do usuário (`feature_surface` do `.claude/risk.conf`; sem ele, todo código fora de testes,
   e a primeira linha diz isso). Escolher as três a cinco features principais nas rotas, telas e comandos dessa lista,
   na documentação e no que o desenvolvedor disser. Sem `feature_surface`, propor no plano os globs dessas features
   para a chave: a skill `lead` grava o `risk.conf`, que é caminho protegido.
3. Receita: trocar cada `<...>` das seis seções (Launch, Doctor, Drive, Evidence, Cleanup, Helpers) pelo que sai do
   repositório (comando que sobe, endpoint de saúde, rotas, seletores), nunca por exemplo genérico, e escrever um
   arquivo por feature em `features/`, nas quatro seções do `features/README.md`.
4. Provar de ponta a ponta uma vez, nesta ordem: Launch, Doctor, Drive de uma feature do mapa, Evidence e Cleanup.
   Skill que nunca rodou é rascunho: sem a prova, o resultado é bloqueado.
5. Commit só da pasta da skill (e do `risk.conf`, se o plano o incluiu), com o resultado na primeira linha do relatório:
   **criada** (provada, com a evidência da condução) ou **bloqueada** (pré-condição ausente, aplicação que não sobe).

## Manter

Disparado pelo aviso do `map-staleness.mjs` no início da sessão ou a pedido do desenvolvedor. Atualiza o mapa e a
receita, nunca o código do produto.

1. Ponto de partida: `node ${CLAUDE_PLUGIN_ROOT}/scripts/map-staleness.mjs --desde verify-<app>` devolve, em JSON, o
   commit da última mudança no mapa (`sha`, o mesmo que o aviso cita), a data, os commits desde então que tocaram a
   superfície e os arquivos deles. `sha` nulo é mapa nunca commitado: provar a skill (passo 4 do Criar) antes.
2. Para cada arquivo de `features/` que esses arquivos tocam, um subagente somente leitura (`explore`) compara o
   arquivo com o código atual e devolve as divergências com `arquivo:linha`: rota ou seletor que mudou, subfeature nova
   ou removida, pegadinha que não vale mais.
3. Conferir os commits da lista (`git log --format='%h %s' <sha>..HEAD`) atrás de feature visível ao usuário que falta
   no mapa.
4. Dirigir na aplicação (Launch, Doctor, Drive, Cleanup) cada feature que mudou, para provar a receita nova antes de
   gravá-la.
5. Só editar a pasta da skill: antes de terminar, `git status --porcelain` só lista caminhos em
   `.claude/skills/verify-<app>/`.
6. Terminar em um dos três resultados, dito na primeira linha do relatório:
   - **limpo:** mapa em dia; um commit que só atualiza a linha `Atualizado em` do `features/README.md`, porque o aviso
     conta a partir do último commit no mapa e voltaria em toda sessão;
   - **alterado:** um commit com as correções provadas na aplicação (e um PR, se o desenvolvedor pedir);
   - **bloqueado:** sem commit, com o bloqueio descrito.

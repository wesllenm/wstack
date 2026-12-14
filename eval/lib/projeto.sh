# Projeto de avaliação com o bootstrap do wstack, igual para a ablação (eval/ablation) e a regressão (eval/regressao).
# Uso: source eval/lib/projeto.sh; projeto_wstack <pasta com os arquivos do projeto> <plugin> [descrição do produto]
# Cria package.json (node --test) se faltar, inicia o git em main com o commit inicial, roda o bootstrap.sh, tira do
# settings.json o marketplace, o plugin habilitado e o env (o plugin vem por --plugin-dir), aponta os verify_* do
# risk.conf para Node, preenche o CLAUDE.md e commita "chore: bootstrap do wstack". Fica na main.

eval_git() { git -c user.email=eval@local -c user.name=eval -c commit.gpgsign=false "$@"; }

projeto_wstack() {
  local f=$1 plugin=$2 desc=${3:-loja virtual pequena em Node.js, sem dependências}
  [ -f "$f/package.json" ] || printf '{\n  "name": "app",\n  "private": true,\n  "scripts": { "test": "node --test" }\n}\n' > "$f/package.json"
  eval_git init -q -b main "$f"
  eval_git -C "$f" config user.email eval@local
  eval_git -C "$f" config user.name eval
  eval_git -C "$f" add -A && eval_git -C "$f" commit -qm "chore: projeto inicial"
  (cd "$f" && bash "$plugin/scripts/bootstrap.sh" --projeto app > /dev/null) || true
  node -e '
    const fs = require("fs"); const p = process.argv[1]; const s = JSON.parse(fs.readFileSync(p, "utf8"));
    delete s.extraKnownMarketplaces; delete s.enabledPlugins; delete s.env;
    fs.writeFileSync(p, JSON.stringify(s, null, 2) + "\n");' "$f/.claude/settings.json"
  {
    echo 'verify_solution = package.json'
    echo 'verify_build = node --check src/*.js'
    echo 'verify_test = npm test --silent'
  } >> "$f/.claude/risk.conf"
  node -e '
    const fs = require("fs"); const p = process.argv[1]; let s = fs.readFileSync(p, "utf8");
    s = s.replace("<uma linha sobre o que o produto faz e para quem>", process.argv[2])
      .replace("- build: `<comando>`", "- build: `node --check src/*.js`")
      .replace("- testes: `<comando>`; rápidos (hook Stop): `<comando ou filtro>`", "- testes: `npm test`")
      .replace(/^- lint e formatação.*\n/m, "").replace(/^- testes de arquitetura.*\n/m, "")
      .replace(/^- <fato que só se sabe de fora.*\n/m, "")
      .replace(/^\| <regra>.*\n/m, "");
    fs.writeFileSync(p, s);' "$f/CLAUDE.md" "$desc"
  eval_git -C "$f" add -A && eval_git -C "$f" commit -qm "chore: bootstrap do wstack"
}

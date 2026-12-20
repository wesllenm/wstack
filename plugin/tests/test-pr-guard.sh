#!/usr/bin/env bash
# pr-guard (PreToolUse em Bash e na ferramenta MCP create_pull_request): PR com head numa ref de checkpoint wip/ é
# recusado (o checkpoint fica fora do teto da concessão porque não vira PR); head que o hook não lê pede aprovação; PR
# de branch de atividade passa calado. Sem rede: o hook só lê o texto e, no gh pr create sem --head, a branch atual.
# Uso: test-pr-guard.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/pr-guard-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
repo=$work/repo
git init -q -b feat/x "$repo" && git -C "$repo" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base

run() { # run <json> -> "<código>|<decisão>"
  local out rc
  out=$(printf '%s' "$1" | bash "$plugin/hooks/pr-guard.sh" 2> /dev/null); rc=$?
  printf '%s|%s' "$rc" "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<< "$out" 2> /dev/null)"
}
bashj() { jq -cn --arg c "$1" --arg d "${CWD:-$repo}" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}'; }
expect() { # expect <ok|ask|deny> <comando>
  local got want
  got=$(run "$(bashj "$2")")
  case $1 in ok) want='0|' ;; ask) want='0|ask' ;; deny) want='2|' ;; esac
  [ "$got" = "$want" ] || { echo "FALHOU: esperado $1, obtido $got: $2"; fails=$((fails + 1)); }
}

# PR de branch de atividade: calado, também com aspas no título e corpo de arquivo
expect ok 'gh pr create --head feat/x --title "título com espaço" --body-file /tmp/b.md --draft'
expect ok "gh api repos/acme/app/pulls -f title='feat: x' -f head=claude/eager-x -f base=main -F draft=true -F body=@/tmp/pr.md"
expect ok 'gh pr create --title t'
expect ok 'gh api repos/acme/app/pulls/12 --jq .head.ref'
expect ok 'gh api repos/acme/app/pulls -X GET -f state=open'
expect ok 'git log --oneline -1'
expect ok 'echo wip/x pulls'
expect ok 'gh api repos/{owner}/{repo}/pulls -f head=claude/x -f title=t'
expect ok "gh api graphql -f query='mutation{createPullRequest(input:{headRefName:\"claude/x\",body:\"ver wip/ antigo\"}){clientMutationId}}'"

# head numa ref wip/: recusado, em toda forma lida
expect deny 'gh pr create --head wip/permissoes-1 --title t'
expect deny 'gh pr create -H wip/permissoes-1 --title t'
expect deny 'gh pr create --head=wip/permissoes-1'
expect deny 'gh pr create -R acme/app --head acme:wip/permissoes-1'
expect deny 'gh api repos/acme/app/pulls -f title=t -f head=wip/permissoes-1 -f base=main'
expect deny 'gh api /repos/acme/app/pulls -X POST --field head=acme:wip/permissoes-1'
expect deny 'gh api https://api.github.com/repos/acme/app/pulls --raw-field=head=wip/a-2'
expect deny "gh api repos/acme/app/pulls -f 'head=wip/a-2'"
expect deny 'gh api repos/acme/app/pulls -f head=refs/heads/wip/a-2'
expect deny 'git push origin HEAD:refs/heads/wip/a-1 && gh pr create --head wip/a-1'
expect deny $'# abre o PR\ngh pr create --head wip/a-1'
expect deny 'gh pr new --head wip/a-1'
expect deny 'gh api repos/acme/app/pulls -fhead=wip/a-1 -f title=t'
expect deny 'gh api repos/acme/app/pulls -Fhead=wip/a-1'
expect deny 'gh api repos/acme/app/pulls -f=head=wip/a-1'
expect deny 'gh api repos/{owner}/{repo}/pulls -f head=wip/a-1'
expect ask 'gh api repos/{owner}/{repo}/pulls --input=/tmp/pr.json'
expect deny "gh api graphql -f query='mutation { createPullRequest(input: {headRefName: \"wip/a-1\", baseRefName: \"main\"}) { pullRequest { url } } }'"
# sem --head, o gh usa a branch atual
git -C "$repo" switch -q -c wip/a-3
expect deny 'gh pr create --title t'
git -C "$repo" switch -q feat/x

# head que o hook não lê: pede aprovação
expect ask 'gh pr create --head "$B" --title t'
expect ask 'gh pr create --head `git branch --show-current`'
expect ask 'gh pr create --head $(git branch --show-current)'
expect ask 'gh api repos/acme/app/pulls -f head=$B'
expect ask 'gh api repos/acme/app/pulls -F head=@/tmp/h.txt'
expect ask 'gh api repos/acme/app/pulls --input /tmp/pr.json'
expect ask "gh api graphql -f query=\"mutation { createPullRequest(input: {headRefName: \\\"\$H\\\"}) { pullRequest { url } } }\""

# ferramenta MCP de criar PR
mcp() { jq -cn --arg t "$1" --arg h "$2" '{tool_name:$t,tool_input:{owner:"acme",repo:"app",head:$h,base:"main",title:"t"}}'; }
[ "$(run "$(mcp mcp__github__create_pull_request wip/a-1)")" = '2|' ] || { echo "FALHOU: MCP com head wip/ passou"; fails=$((fails + 1)); }
[ "$(run "$(mcp mcp__github__create_pull_request acme:wip/a-1)")" = '2|' ] || { echo "FALHOU: MCP com dono:wip/ passou"; fails=$((fails + 1)); }
[ "$(run "$(mcp mcp__github__create_pull_request feat/x)")" = '0|' ] || { echo "FALHOU: MCP com branch de atividade não passou"; fails=$((fails + 1)); }
[ "$(run "$(mcp mcp__github__list_pull_requests wip/a-1)")" = '0|' ] || { echo "FALHOU: outra ferramenta MCP julgada"; fails=$((fails + 1)); }

# o hooks.json chama o pr-guard no Bash e na ferramenta MCP de criar PR
hooks=$plugin/hooks/hooks.json
jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command | contains("pr-guard.sh"))' "$hooks" > /dev/null || { echo "FALHOU: pr-guard fora do PreToolUse em Bash"; fails=$((fails + 1)); }
m=$(jq -r '.hooks.PreToolUse[] | select(.hooks[].command | contains("pr-guard.sh")) | .matcher' "$hooks" | grep -v '^Bash$')
[[ mcp__github__create_pull_request =~ ^($m)$ ]] || { echo "FALHOU: matcher do MCP não casa create_pull_request: $m"; fails=$((fails + 1)); }

if [ "$fails" -eq 0 ]; then echo "test-pr-guard: todos os casos passaram"; exit 0; fi
echo "test-pr-guard: $fails falha(s)"
exit 1

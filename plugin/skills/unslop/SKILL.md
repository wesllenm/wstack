---
name: unslop
description: >
  Limpa texto técnico em português brasileiro: tira enfeite, muleta e cara de texto gerado de mensagem de commit,
  descrição de PR, documentação (README, docs/decisions.md, gotchas), relatório e comentário de revisão. Carregar
  antes de escrever qualquer um desses textos, quando a skill commit pedir, ou quando o desenvolvedor pedir para
  revisar ou enxugar um texto (/unslop).
argument-hint: <arquivo ou texto a limpar>
---

# Unslop

Texto técnico bom diz o que mudou, por quê e o que isso causa, com o nome das coisas e números onde houver. O leitor é um colega com pressa e o diff aberto. Tudo o que não muda a compreensão dele sai.

## Como aplicar

1. Escrever primeiro, limpar depois: o rascunho vai para um arquivo da pasta temporária da sessão.
2. Rodar `node ${CLAUDE_PLUGIN_ROOT}/scripts/slop-check.mjs <arquivo>`. **Erro** sai sempre. **Aviso** é suspeita: manter só se a palavra disser algo que a troca não diz (um número, um nome, uma consequência), e nesse caso a frase precisa mostrar isso.
3. Reler com as seções abaixo, que pegam o que o script não pega.
4. O texto limpo é o que vai para o commit (`git commit -F <arquivo>`), para o corpo do PR (`-F body=@<arquivo>` no `gh api`, skill `commit`) ou para o arquivo de documentação.

## Cortar

- **Narração do processo:** "rodei os testes", "o agente analisou", "após investigar". O que importa é o resultado e a evidência.
- **Lista que repete o diff:** arquivo por arquivo, função por função. O diff mostra o quê; o texto diz por quê.
- **Hedge em cascata:** "pode potencialmente", "de certa forma", "em alguns casos talvez". Uma ressalva, a verdadeira, com o caso.

## Trocar

| Em vez de | Escrever |
|---|---|
| a realização / a implementação de | o verbo: "implementar", "validar" |

Anglicismo: identificador e termo consagrado no time ficam como são (commit, merge, deploy, pull request, build, endpoint). Verbo aportuguesado ("deployar", "mergear") só se o projeto já usa; na dúvida, "publicar", "integrar".

## Formato

- Título de commit e de seção com só a primeira letra maiúscula (e nomes próprios), sem ponto final e sem emoji.
- Negrito no máximo um por parágrafo, para o termo que o leitor precisa achar de novo. Itálico quase nunca.
- Lista só para itens paralelos de verdade; duas ideias ligadas são uma frase.
- Travessão para aposto ou separação em campo de formato fixo; no meio da prosa, vírgula, dois-pontos ou ponto resolvem quase sempre.
- Parágrafo curto: uma ideia. Frase acima de umas 35 palavras costuma ser duas.

## Gramática que o texto gerado erra

- Crase: "à disposição", "às 10h", "devido à falha"; nunca antes de verbo ("a partir de", "a fazer") nem de masculino.
- "Onde" só para lugar; para situação ou caso, "em que", "quando", "no qual".
- Concordância com o sujeito posposto: "Foram removidos os testes", não "Foi removido os testes".
- Infinitivo no título de commit (skill `commit`): "corrigir", não "corrigido" nem "corrige".

## Restrições

- Não mudar o conteúdo técnico ao limpar: número, nome de símbolo, caminho, comando e citação ficam idênticos.
- Texto escrito pelo desenvolvedor só é limpo quando ele pede.
- Formato fixo de skill (relatório, Registro, candidato de revisão) segue o formato da skill, mesmo que use travessão e listas.

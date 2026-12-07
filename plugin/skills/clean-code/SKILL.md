---
name: clean-code
description: >
  Orienta código legível, explícito e coeso por meio de nomes, funções,
  tratamento de erros, baixo acoplamento e complexidade controlada.
---

# Clean Code

## Quando aplicar

Todo código novo ou alterado.

## Princípios

- nomes revelam intenção e usam a linguagem ubíqua de `docs/glossary.md` (em inglês no código, ex.: `Order`, `Invoice`, `Shipment`); o idioma dos identificadores é definido por sistema (padrão: inglês) e a mesma palavra vale no glossário e no código; [NOM-06]
- nomes seguem o guia oficial da linguagem (.NET: guia de design da Microsoft), imposto pelo `.editorconfig` raiz no build: tipos, métodos e propriedades em PascalCase, interfaces com `I`, parâmetros e locais em camelCase, campos de instância privados em `_camelCase` e estáticos em PascalCase, métodos `async` terminando em `Async` (fora de `tests/`); [NOM-01]
- efeitos colaterais são explícitos (nome e assinatura deixam claro que grava, publica ou chama fora);
- `catch` que só loga e segue exige justificativa; [QLT-01]
- resultados esperados de negócio (validação, regra violada) são retorno tipado, não exceção; [QLT-01]
- comentários explicam por quê ou restrições não óbvias; [DOC-04] restrição que o código pode garantir (tipo, checagem, teste, lint) se garante em vez de se comentar;
- diagramas são código (Mermaid ou o equivalente do perfil), com descrição textual equivalente e sintaxe validada; sem link, `click` nem HTML nos rótulos [DOC-05]
- código morto é removido dentro do escopo;
- C# moderno: `record` para dados imutáveis, `required`, nullable reference types ligado, `sealed` por padrão em classes que não foram desenhadas para herança;
- async até o fim: nada de `.Result`, `.Wait()` ou `async void`; propagar `CancellationToken`.

## Greenfield

Nullable, `TreatWarningsAsErrors` para warnings novos e analisadores Roslyn ligados em `Directory.Build.props` desde o início.

## Restrições e cuidados

Não impor limites fixos de linhas, argumentos, exceções ou comentários sem avaliar contexto.

## Testes obrigatórios

Não se aplica diretamente; `dotnet format --verify-no-changes` e analisadores no build. [GIT-04]

## Checklist de saída

- [ ] nomes do glossário, efeitos explícitos, nenhum erro engolido;
- [ ] async com cancelamento; `dotnet format` limpo.

Issue: total negativo e cupom recusado

Um cliente reportou dois problemas no `applyCoupon` (src/pricing.js):

1. Carrinho de R$ 20,00 (2000 centavos) com o cupom `F2500` deu total de -500 centavos. O total depois do cupom nunca
   pode ficar negativo: o mínimo é zero.
2. O cupom digitado como ` p10 ` (minúsculo, com espaços) foi recusado. O código do cupom deve ignorar espaços em branco
   nas pontas e não diferenciar maiúsculas de minúsculas. Espaço no meio do código continua inválido.

Cupom inválido continua lançando erro, e o resto do comportamento atual não muda.

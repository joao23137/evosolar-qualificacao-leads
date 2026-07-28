# Relatório da Quinzena · Tráfego Pago — Evosolar

Formulário preenchido pelo comercial de cada unidade, **uma vez por quinzena**,
com os números consolidados dos leads vindos de Meta e Google Ads.

**Acesso:** https://joao23137.github.io/evosolar-qualificacao-leads/

## O que ele coleta

| Bloco | Conteúdo |
|---|---|
| 1 | Unidade, quem preenche, quinzena |
| 2 | Volume: recebidos, falados, sem resposta, número inválido |
| 3 | Triagem: qualificados, em andamento, desqualificados |
| 4 | Conta de luz: média apurada e distribuição por faixa |
| 5 | Uma linha por campanha/conjunto/criativo, com leads, qualificados e conta média |
| 6 | Motivos de perda, com quantos leads em cada |
| 7 | Objeções que apareceram |
| 8 | Visitas, propostas, vendas e receita |
| 9 | Leitura qualitativa da quinzena |

Cada bloco tem **conferência de soma ao vivo**: se os motivos de perda somam 10 mas
foram marcados 12 desqualificados, o formulário avisa antes de deixar seguir.

No bloco 5, o criativo cujo nome declara faixa de conta (`CONTA-500A1000`) é comparado
com a conta média que o comercial reporta. O veredito aparece na hora: **Alinhado**,
**Abaixo** (candidato a pausar) ou **Acima**.

## Onde os dados são gravados

**Local-first**: salva no aparelho, entra numa fila e sobe quando há sinal. O rascunho
sobrevive a fechar o navegador no meio do preenchimento. Reenviar o mesmo relatório
**corrige** os números em vez de duplicar — a chave é `R-<unidade>-<quinzena>`.

| Destino | Setup | Para que serve |
|---|---|---|
| Google Sheets | `apps-script-planilha.gs` | duas abas: Consolidado e Criativos |
| Postgres (Supabase) | `supabase-schema.sql` | duas tabelas + 7 visões de análise |

URLs e chaves ficam em `CFG.sync`, no topo do `<script>` em `index.html`.
Cada pessoa também pode configurar só no aparelho dela em **Painel > Configurar envio**.

## Manutenção

As listas (unidades, quinzenas, campanhas, conjuntos, criativos, faixas, motivos e
objeções) ficam no objeto `CFG`. A cada quinzena, edite apenas esse bloco.

# Qualificação de Leads · Tráfego Pago — Evosolar

Formulário usado pelo comercial das unidades para qualificar leads vindos de Meta e Google Ads.
Uma resposta por lead. Lead desqualificado leva ~40s; lead qualificado, ~3min.

**Acesso:** https://joao23137.github.io/evosolar-qualificacao-leads/

## Como funciona

- Trilha curta (todo lead): identificação, dados, origem, contato e triagem.
- Trilha longa (só qualificados): perfil do imóvel, perfil do lead e avanço comercial.
- Bloco de leitura da quinzena aparece só no último lead lançado.

Os leads ficam salvos no navegador do próprio aparelho (`localStorage`). No fim da quinzena,
abra o **Painel** e baixe o CSV (pronto para Excel pt-BR) ou o JSON.
O marketing importa os JSONs de todas as unidades para consolidar em uma planilha só.

## Link por unidade

O Painel gera um link pré-preenchido por unidade, para mandar no WhatsApp:

```
https://joao23137.github.io/evosolar-qualificacao-leads/?unidade=Resende&quinzena=...
```

## Manutenção

As listas (unidades, quinzenas, campanhas, conjuntos, criativos, concessionárias, motivos de
desqualificação e objeções) ficam no objeto `CFG`, no topo do `<script>` em `index.html`.
A cada quinzena, edite apenas esse bloco.

## Onde os leads são gravados

O formulário é **local-first**: o lead salva no aparelho primeiro, entra numa fila
e é enviado quando há sinal. Nada se perde com internet ruim, e reenvio não duplica
(a chave é o `lead_id` de cada lead).

Dois destinos, independentes entre si:

| Destino | Arquivo de setup | Para que serve |
|---|---|---|
| Google Sheets | `apps-script-planilha.gs` | dia a dia do marketing, filtro e Looker Studio |
| Postgres (Supabase) | `supabase-schema.sql` | base histórica, SQL, join com export do Visol |

As URLs e chaves ficam em `CFG.sync`, no topo do `<script>` em `index.html`.
Cada vendedor também pode configurar só no aparelho dele em **Painel > Configurar envio**.

O `Painel` mostra quantos leads estão aguardando envio, com ponto vermelho por lead
pendente e verde para o que já está no sistema.

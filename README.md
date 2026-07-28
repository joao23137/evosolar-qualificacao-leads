# Relatório da Quinzena · Tráfego Pago — Evosolar

Preenchido pelo comercial de cada unidade, **uma vez por quinzena**, com os números dos
leads de Meta e Google Ads. Só dados que existem no Visol — nada de opinião ou percepção.

**Acesso:** https://joao23137.github.io/evosolar-qualificacao-leads/

## Os 7 blocos

| Bloco | Conteúdo | Para que serve na campanha |
|---|---|---|
| 1 | Unidade, quem preenche, quinzena | chave do relatório |
| 2 | Recebidos, falados, sem resposta, número inválido | mede qualidade e fraude do lead |
| 3 | Qualificados, em andamento, desqualificados | taxa de qualificação real |
| 4 | Conta média e distribuição por faixa | compara com a faixa que os anúncios prometem |
| 5 | Uma linha por campanha/conjunto/criativo | diz qual criativo pausar |
| 6 | Motivos de perda, com quantos leads em cada | corrige segmentação e copy |
| 7 | Propostas, vendas, receita | fecha o funil até o dinheiro |

Cada bloco **confere a própria soma** contra os totais declarados. Se os motivos de perda
somam 10 mas foram marcados 12 desqualificados, o formulário avisa antes de deixar seguir.

No bloco 5, o criativo cujo nome declara faixa de conta (`CONTA-500A1000`) é comparado com
a conta média reportada. O veredito sai na hora: **Alinhado**, **Abaixo** (candidato a
pausar) ou **Acima**.

## Onde os dados são gravados

**Local-first**: salva no aparelho, entra numa fila e sobe quando há sinal. O rascunho
sobrevive a fechar o navegador no meio. Reenviar o mesmo relatório **corrige** os números
em vez de duplicar — a chave é `R-<unidade>-<quinzena>`.

| Destino | Setup | Estrutura |
|---|---|---|
| Google Sheets | `apps-script-planilha.gs` | abas Consolidado e Criativos |
| Postgres (Supabase) | `supabase-schema.sql` | tabelas `relatorios` e `relatorio_criativos` + 6 visões |

URLs e chaves ficam em `CFG.sync`, no topo do `<script>` em `index.html`.
Cada pessoa também pode configurar só no aparelho dela em **Painel > Configurar envio**.

## Manutenção

As listas (unidades, quinzenas, campanhas, conjuntos, criativos, faixas e motivos de perda)
ficam no objeto `CFG`. A cada quinzena, edite apenas esse bloco.

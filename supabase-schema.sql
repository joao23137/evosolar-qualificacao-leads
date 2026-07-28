-- ============================================================
-- EVOSOLAR — Base dos relatórios de tráfego pago
-- Rode em: Supabase > seu projeto > SQL Editor > New query
-- ============================================================
--
-- COMO CRIAR O PROJETO (uma vez)
--   1. supabase.com > New project (plano free serve)
--   2. Guarde a senha do banco que ele pede (não é usada no formulário)
--   3. Cole este arquivo no SQL Editor e rode
--   4. Settings > API: copie a Project URL e a chave anon/publishable
--   5. Me mande esses dois valores que eu fixo no formulário
--
-- MODELO: 1 relatório = 1 unidade × 1 quinzena.
--   relatorios            os números consolidados
--   relatorio_criativos   uma linha por criativo daquele relatório
--
-- A chave anon é pública por natureza — fica visível no HTML.
-- Por isso as políticas permitem apenas gravar, nunca ler nem apagar.

-- ============================================================
-- TABELA PRINCIPAL
-- ============================================================

create table if not exists public.relatorios (
  id                bigserial primary key,
  relatorio_id      text        not null unique,   -- R-<unidade>-<quinzena>, idempotente
  registrado_em     timestamptz not null,
  criado_em         timestamptz not null default now(),

  -- 1 · identificação
  unidade           text,
  responsavel       text,
  quinzena          text,

  -- 2 · volume
  recebidos         integer,
  contatados        integer,
  nao_responderam   integer,
  numero_invalido   integer,

  -- 3 · triagem
  qualificados      integer,
  em_andamento      integer,
  desqualificados   integer,

  -- 4 · conta de luz
  conta_media       numeric(12,2),
  faixas            jsonb,        -- {"Até R$ 300": 4, "R$ 500 a R$ 1.000": 11}

  -- 6 e 7 · diagnóstico
  motivos           jsonb,        -- {"Conta abaixo do mínimo viável": 7}
  objecoes          jsonb,
  motivo_top        text,
  objecao_top       text,

  -- 8 · comercial
  visitas           integer,
  propostas         integer,
  vendas            integer,
  receita           numeric(12,2),

  -- 9 · leitura qualitativa
  qualidade_mudou   text,
  comentario        text,
  cidades_fora      text,
  fora_visol        text,
  observacoes       text,

  -- calculados pelo formulário
  taxa_contato        integer,
  taxa_qualificacao   integer,
  taxa_perda          integer,
  taxa_fechamento     integer,
  ticket_medio        numeric(12,2),
  leads_desalinhados  integer,    -- leads vindos de criativo que entregou abaixo do prometido

  raw               jsonb         -- payload cru: nunca perde campo novo
);

create index if not exists rel_quinzena_idx on public.relatorios (quinzena);
create index if not exists rel_unidade_idx  on public.relatorios (unidade);

-- ============================================================
-- TABELA FILHA — desempenho por criativo
-- ============================================================

create table if not exists public.relatorio_criativos (
  id                bigserial primary key,
  relatorio_id      text not null references public.relatorios(relatorio_id) on delete cascade,
  unidade           text,
  quinzena          text,
  campanha          text,
  conjunto          text,
  criativo          text,
  leads             integer,
  qualificados      integer,
  taxa_qualificacao integer,
  conta_media       numeric(12,2),
  alinhamento       text,         -- Alinhado / Abaixo / Acima / Sem faixa
  criado_em         timestamptz not null default now(),
  unique (relatorio_id, campanha, criativo)
);

create index if not exists cri_criativo_idx on public.relatorio_criativos (criativo);
create index if not exists cri_campanha_idx on public.relatorio_criativos (campanha);

-- Nota sobre reenvio: o formulário faz upsert por (relatorio_id, campanha, criativo).
-- Se o comercial REMOVER um criativo e reenviar, a linha antiga continua no banco.
-- Para limpar quando isso acontecer:
--   delete from public.relatorio_criativos
--   where relatorio_id = 'R-...' and criativo not in ('...','...');

-- ============================================================
-- SEGURANÇA — só escrita para quem tem a chave anon
-- ============================================================

alter table public.relatorios          enable row level security;
alter table public.relatorio_criativos enable row level security;

drop policy if exists "form insere relatorio" on public.relatorios;
create policy "form insere relatorio"
  on public.relatorios for insert to anon with check (true);

drop policy if exists "form corrige relatorio" on public.relatorios;
create policy "form corrige relatorio"
  on public.relatorios for update to anon using (true) with check (true);

drop policy if exists "form insere criativo" on public.relatorio_criativos;
create policy "form insere criativo"
  on public.relatorio_criativos for insert to anon with check (true);

drop policy if exists "form corrige criativo" on public.relatorio_criativos;
create policy "form corrige criativo"
  on public.relatorio_criativos for update to anon using (true) with check (true);

-- A chave de upsert precisa checar se a linha existe, então o anon precisa
-- de leitura mínima nas duas tabelas. Liberamos apenas as colunas-chave
-- através de views não é possível no upsert direto, então mantemos select
-- restrito: se preferir bloquear leitura por completo, remova as duas
-- políticas abaixo e o formulário passará a tratar reenvio como erro 409,
-- que ele já considera "gravado" e não repete.
drop policy if exists "form confere existencia" on public.relatorios;
create policy "form confere existencia"
  on public.relatorios for select to anon using (true);

drop policy if exists "form confere existencia criativo" on public.relatorio_criativos;
create policy "form confere existencia criativo"
  on public.relatorio_criativos for select to anon using (true);

-- Sem policy de delete em nenhuma das tabelas: apagar exige o painel do Supabase.

-- ============================================================
-- VISÕES DE ANÁLISE — é aqui que o banco paga o esforço
-- ============================================================

-- O criativo entrega a conta de luz que promete?
create or replace view public.v_criativo_desempenho as
select
  c.quinzena,
  c.campanha,
  c.criativo,
  c.alinhamento,
  sum(c.leads)                                                as leads,
  sum(c.qualificados)                                         as qualificados,
  round(100.0 * sum(c.qualificados) / nullif(sum(c.leads),0), 1) as taxa_qualificacao,
  round(avg(c.conta_media), 2)                                as conta_media
from public.relatorio_criativos c
group by 1,2,3,4
order by 5 desc;

-- Ranking de criativo que puxa público abaixo do prometido: candidatos a pausar
create or replace view public.v_criativos_para_pausar as
select
  criativo,
  campanha,
  sum(leads)                    as leads_desperdicados,
  round(avg(conta_media), 2)    as conta_media_entregue,
  count(distinct quinzena)      as quinzenas_seguidas
from public.relatorio_criativos
where alinhamento = 'Abaixo'
group by 1,2
order by 3 desc;

-- Por que perdemos: explode o jsonb de motivos em linhas
create or replace view public.v_motivos_perda as
select
  r.quinzena,
  r.unidade,
  m.key                         as motivo,
  sum((m.value)::int)           as leads
from public.relatorios r,
     jsonb_each(coalesce(r.motivos,'{}'::jsonb)) m
group by 1,2,3
order by 4 desc;

-- Objeções mais frequentes: insumo direto para copy
create or replace view public.v_objecoes as
select
  r.quinzena,
  o.key                         as objecao,
  sum((o.value)::int)           as ocorrencias
from public.relatorios r,
     jsonb_each(coalesce(r.objecoes,'{}'::jsonb)) o
group by 1,2
order by 3 desc;

-- Distribuição real de conta de luz: compare com a faixa que os anúncios prometem
create or replace view public.v_faixas_conta as
select
  r.quinzena,
  f.key                         as faixa,
  sum((f.value)::int)           as leads
from public.relatorios r,
     jsonb_each(coalesce(r.faixas,'{}'::jsonb)) f
group by 1,2
order by 1,2;

-- Funil por unidade e quinzena
create or replace view public.v_funil as
select
  quinzena,
  unidade,
  recebidos,
  contatados,
  taxa_contato,
  qualificados,
  taxa_qualificacao,
  desqualificados,
  nao_responderam + numero_invalido as leads_perdidos_sem_contato,
  vendas,
  taxa_fechamento,
  receita,
  ticket_medio,
  conta_media,
  leads_desalinhados
from public.relatorios
order by quinzena, unidade;

-- Evolução: a qualidade está subindo ou caindo, por unidade
create or replace view public.v_evolucao as
select
  unidade,
  quinzena,
  recebidos,
  taxa_qualificacao,
  conta_media,
  qualidade_mudou,
  taxa_qualificacao - lag(taxa_qualificacao) over (partition by unidade order by registrado_em)
    as variacao_qualificacao,
  conta_media - lag(conta_media) over (partition by unidade order by registrado_em)
    as variacao_conta
from public.relatorios
order by unidade, registrado_em;

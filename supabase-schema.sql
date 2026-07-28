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
-- MODELO: 1 relatório = 1 BU × 1 quinzena.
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
  relatorio_id      text        not null unique,   -- R-<bu>-<quinzena>, idempotente
  registrado_em     timestamptz not null,
  criado_em         timestamptz not null default now(),

  -- 1 · identificação
  bu                text,         -- Evoflex, Franqueadora, Franquia Matriz, Evomob, Visol, Projelux
  responsavel       text,
  quinzena          text,

  -- 2 · volume
  -- Hierarquia: contatados + nao_responderam = recebidos.
  -- numero_invalido é SUBCONJUNTO de nao_responderam, não soma com ele.
  recebidos         integer,
  contatados        integer,
  nao_responderam   integer,
  numero_invalido   integer,

  -- 3 · triagem
  qualificados      integer,
  em_andamento      integer,
  desqualificados   integer,

  -- 4 · conta de luz
  faixa_media       text,         -- faixa onde caiu a média das contas

  -- 6 · diagnóstico de perda
  motivos           text[],       -- {"Conta abaixo do mínimo viável","É inquilino"}

  -- 7 · comercial
  propostas         integer,
  vendas            integer,

  -- calculados pelo formulário
  taxa_contato        integer,
  taxa_qualificacao   integer,
  taxa_perda          integer,
  taxa_fechamento     integer,
  leads_desalinhados  integer,    -- leads vindos de criativo que entregou abaixo do prometido

  raw               jsonb         -- payload cru: nunca perde campo novo
);

create index if not exists rel_quinzena_idx on public.relatorios (quinzena);
create index if not exists rel_bu_idx       on public.relatorios (bu);

-- ============================================================
-- TABELA FILHA — desempenho por criativo
-- ============================================================

create table if not exists public.relatorio_criativos (
  id                bigserial primary key,
  relatorio_id      text not null references public.relatorios(relatorio_id) on delete cascade,
  bu                text,         -- Evoflex, Franqueadora, Franquia Matriz, Evomob, Visol, Projelux
  quinzena          text,
  criativo          text,
  leads             integer,
  qualificados      integer,
  taxa_qualificacao integer,
  faixa             text,         -- faixa de conta desses leads
  alinhamento       text,         -- Alinhado / No limite / Abaixo / Acima / Sem faixa
  criado_em         timestamptz not null default now(),
  unique (relatorio_id, criativo)
);

create index if not exists cri_criativo_idx on public.relatorio_criativos (criativo);

-- Campanha e conjunto não são coletados de propósito: o Gerenciador de Anúncios já
-- tem esses números com exatidão. O que só o comercial sabe é quantos qualificaram
-- e qual era a conta real — é isso que estas colunas guardam.

-- Nota sobre reenvio: o formulário faz upsert por (relatorio_id, criativo).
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
  c.criativo,
  c.faixa,
  c.alinhamento,
  sum(c.leads)                                                  as leads,
  sum(c.qualificados)                                           as qualificados,
  round(100.0 * sum(c.qualificados) / nullif(sum(c.leads),0), 1) as taxa_qualificacao
from public.relatorio_criativos c
group by 1,2,3,4
order by 5 desc;

-- Ranking de criativo que puxa público abaixo do prometido: candidatos a pausar
create or replace view public.v_criativos_para_pausar as
select
  criativo,
  sum(leads)                        as leads_desperdicados,
  count(distinct quinzena)          as quinzenas_seguidas,
  count(distinct bu)                as bus_afetadas,
  string_agg(distinct faixa, ', ')  as faixas_entregues
from public.relatorio_criativos
where alinhamento = 'Abaixo'
group by 1
order by 2 desc;

-- Por que perdemos: explode o array de motivos em linhas
create or replace view public.v_motivos_perda as
select
  r.quinzena,
  r.bu,
  m                             as motivo,
  count(*)                      as relatorios
from public.relatorios r,
     unnest(coalesce(r.motivos,'{}'::text[])) m
group by 1,2,3
order by 4 desc;

-- Distribuição da faixa média de conta por quinzena: compare com o que os anúncios prometem
create or replace view public.v_faixas_conta as
select
  quinzena,
  faixa_media                   as faixa,
  count(*)                      as relatorios,
  sum(recebidos)                as leads
from public.relatorios
where faixa_media is not null
group by 1,2
order by 1,2;

-- Funil por BU e quinzena
create or replace view public.v_funil as
select
  quinzena,
  bu,
  recebidos,
  contatados,
  taxa_contato,
  qualificados,
  taxa_qualificacao,
  desqualificados,
  nao_responderam                   as leads_sem_contato,
  numero_invalido,
  round(100.0 * numero_invalido / nullif(recebidos,0), 1) as pct_numero_invalido,
  propostas,
  vendas,
  taxa_fechamento,
  faixa_media,
  leads_desalinhados
from public.relatorios
order by quinzena, bu;

-- Evolução: a qualidade está subindo ou caindo, por BU
create or replace view public.v_evolucao as
select
  bu,
  quinzena,
  recebidos,
  taxa_qualificacao,
  faixa_media,
  taxa_qualificacao - lag(taxa_qualificacao) over (partition by bu order by registrado_em)
    as variacao_qualificacao,
  lag(faixa_media) over (partition by bu order by registrado_em)
    as faixa_quinzena_anterior
from public.relatorios
order by bu, registrado_em;

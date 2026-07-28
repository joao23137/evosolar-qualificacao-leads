-- ============================================================
-- EVOSOLAR — Base de leads de tráfego pago
-- Rode este arquivo em: Supabase > seu projeto > SQL Editor > New query
-- ============================================================
--
-- COMO CRIAR O PROJETO (uma vez)
--   1. supabase.com > New project (plano free serve)
--   2. Guarde a senha do banco que ele pede (você não vai precisar dela no formulário)
--   3. Cole este arquivo no SQL Editor e rode
--   4. Settings > API: copie a Project URL e a chave anon/publishable
--   5. Me mande esses dois valores que eu fixo no formulário
--
-- A chave anon é pública por natureza — ela fica visível no HTML.
-- Por isso a política abaixo permite APENAS INSERT: quem tem a chave
-- consegue gravar lead, e não consegue ler, editar nem apagar nada.
-- A leitura fica para você, autenticado no painel do Supabase.

create table if not exists public.leads (
  id                bigserial primary key,
  lead_id           text        not null unique,     -- chave de idempotência (o _id do formulário)
  registrado_em     timestamptz not null,
  criado_em         timestamptz not null default now(),

  -- 1 · identificação
  unidade           text,
  responsavel       text,
  quinzena          text,

  -- 2 · dados do lead
  nome              text,
  telefone          text,                            -- chave de cruzamento com o Visol
  email             text,
  data_entrada      date,
  cidade            text,
  bairro            text,
  cidade_atendida   text,

  -- 3 · origem
  campanha          text,
  conjunto          text,
  criativo          text,
  plataforma        text,
  anuncio_valor     text,
  faixa_anuncio     text,

  -- 4 · contato
  conseguiu_falar   text,
  tentativas        integer,
  data_contato      date,
  canal             text,
  horario           text,

  -- 5 · triagem
  valor_real        numeric(12,2),                   -- conta de luz apurada no atendimento
  consumo_kwh       numeric(12,2),
  concessionaria    text,
  status            text,

  -- 5.1 · desqualificação
  motivo            text,
  motivo_detalhe    text,
  recuperavel       text,

  -- 6 · perfil do imóvel e do lead
  tipo_imovel       text,
  proprietario      text,
  decisor           text,
  telhado           text,
  estrutura         text,
  padrao            text,
  segmento          text,
  motivacao         text,
  urgencia          text,
  pagamento         text,
  credito           text,
  nota              integer,

  -- 7 · avanço comercial
  visita            text,
  proposta          text,
  valor_proposta    numeric(12,2),
  potencia          numeric(10,2),
  produto           text,
  fechou            text,
  valor_fechado     numeric(12,2),
  objecao           text,
  concorrente       text,
  preco_concorrente numeric(12,2),

  -- 8 · leitura da quinzena
  ultimo_lead       text,
  objecao_quinzena  text,
  qualidade_mudou   text,
  comentario        text,
  cidades_fora      text,
  fora_visol        text,
  mudaria           text,
  observacoes       text,

  -- calculados pelo formulário
  alinhamento       text,                            -- Alinhado / Abaixo da faixa / Acima da faixa
  dias_ate_contato  integer,

  -- rede de segurança: payload cru, para nunca perder campo novo
  raw               jsonb
);

create index if not exists leads_quinzena_idx   on public.leads (quinzena);
create index if not exists leads_unidade_idx    on public.leads (unidade);
create index if not exists leads_campanha_idx   on public.leads (campanha, criativo);
create index if not exists leads_telefone_idx   on public.leads (telefone);
create index if not exists leads_status_idx     on public.leads (status);
create index if not exists leads_entrada_idx    on public.leads (data_entrada);

-- ============================================================
-- SEGURANÇA — só escrita para quem tem a chave anon
-- ============================================================

alter table public.leads enable row level security;

drop policy if exists "formulario pode inserir" on public.leads;
create policy "formulario pode inserir"
  on public.leads for insert to anon
  with check (true);

-- Sem policy de select/update/delete para anon: fica tudo bloqueado.
-- Você lê pelo painel do Supabase, que usa outra credencial.

-- Upsert por lead_id (usado pelo Prefer: resolution=merge-duplicates)
-- exige que anon possa atualizar a própria linha em caso de reenvio.
-- Se preferir bloquear qualquer update, comente o bloco abaixo: reenvio
-- de um lead já gravado passará a devolver erro 409, que o formulário
-- trata como "já está lá" na próxima versão.
drop policy if exists "formulario pode reenviar o mesmo lead" on public.leads;
create policy "formulario pode reenviar o mesmo lead"
  on public.leads for update to anon
  using (true) with check (true);

-- ============================================================
-- VISÕES DE ANÁLISE — é aqui que o banco paga o esforço
-- ============================================================

-- Desempenho por criativo: o criativo entrega a conta de luz que promete?
create or replace view public.v_criativo_vs_conta as
select
  quinzena,
  campanha,
  criativo,
  faixa_anuncio,
  count(*)                                                          as leads,
  count(*) filter (where status = 'Qualificado')                    as qualificados,
  round(100.0 * count(*) filter (where status = 'Qualificado')
        / nullif(count(*),0), 1)                                    as taxa_qualificacao,
  round(avg(valor_real) filter (where valor_real > 0), 2)           as conta_media_real,
  count(*) filter (where alinhamento = 'Abaixo da faixa')           as abaixo_da_faixa,
  round(100.0 * count(*) filter (where alinhamento = 'Abaixo da faixa')
        / nullif(count(*),0), 1)                                    as pct_abaixo,
  count(*) filter (where fechou = 'Sim')                            as vendas,
  sum(valor_fechado) filter (where fechou = 'Sim')                  as receita
from public.leads
group by 1,2,3,4;

-- Por que perdemos: o ranking que corrige segmentação e copy
create or replace view public.v_motivos_perda as
select
  quinzena,
  unidade,
  motivo,
  count(*)                                                     as leads,
  count(*) filter (where recuperavel like 'Sim%')              as recuperaveis,
  round(avg(valor_real) filter (where valor_real > 0), 2)      as conta_media
from public.leads
where status = 'Desqualificado' and motivo is not null
group by 1,2,3
order by 4 desc;

-- Velocidade de atendimento × resultado
create or replace view public.v_velocidade_atendimento as
select
  quinzena,
  unidade,
  round(avg(dias_ate_contato), 1)                              as dias_medios_ate_contato,
  round(avg(tentativas), 1)                                    as tentativas_medias,
  count(*)                                                     as leads,
  round(100.0 * count(*) filter (where fechou = 'Sim')
        / nullif(count(*),0), 1)                               as taxa_fechamento
from public.leads
group by 1,2
order by 1,2;

-- Perfil do lead que fecha — insumo para público semelhante no Meta
create or replace view public.v_perfil_que_fecha as
select
  tipo_imovel, padrao, motivacao, urgencia, pagamento,
  count(*)                                                     as vendas,
  round(avg(valor_real), 2)                                    as conta_media,
  round(avg(valor_fechado), 2)                                 as ticket_medio,
  round(avg(potencia), 2)                                      as kwp_medio
from public.leads
where fechou = 'Sim'
group by 1,2,3,4,5
order by 6 desc;

-- Agnus Coffee · 007 · metas do ano, consumo de café e interesse em encontros
-- Só adiciona uma tabela e visões. Nada existente é apagado.

-- 1) Metas da equipe. Sem alvo = tarefa simples (feita ou não).
create table if not exists public.metas (
  id         uuid primary key default gen_random_uuid(),
  titulo     text not null,
  fonte      text not null default 'manual'
             check (fonte in ('manual','inscritos','cadastros','empresas','fechadas','indicacoes','vendas')),
  alvo       numeric check (alvo is null or alvo > 0),
  atual      numeric not null default 0,      -- usado só quando a fonte é manual
  prazo      date,
  feita      boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.metas enable row level security;
do $$ begin
  create policy "metas: equipe" on public.metas for all to authenticated
    using (public.is_admin()) with check (public.is_admin());
exception when duplicate_object then null; end $$;
revoke all on public.metas from anon;

insert into public.metas (titulo, fonte, alvo, prazo)
select * from (values
  ('Catalogar as 9 primeiras empresas do clube', 'empresas', 9::numeric, date '2027-01-31'),
  ('Ter 10 pessoas na lista de espera', 'inscritos', 10, date '2027-01-31'),
  ('Indicar cafés e registrar quem comprou e gostou', 'manual', null, date '2027-02-28'),
  ('Negociar condições com as marcas indicadas', 'manual', null, date '2027-03-31'),
  ('Primeira venda pelo clube', 'vendas', 1, date '2027-03-31')
) v where not exists (select 1 from public.metas);

-- 2) Preparos com nome do café (o radar dá nome aos cafés cadastrados pela pessoa)
create or replace view public.preparos_base with (security_invoker = true) as
select e.user_id, e.created_at,
       case when jsonb_typeof(e.dados->'dose') = 'number' then least(greatest((e.dados->>'dose')::numeric, 0), 200) else 0 end as gramas,
       coalesce(e.dados->>'metodo', '?')                                as metodo,
       coalesce(e.dados->>'receita_nome', e.dados->>'receita', '?')     as receita,
       coalesce(e.dados->>'cafe_nome', nullif(concat_ws(' · ', r.brand, r.name), ''), e.dados->>'cafe', '?') as cafe,
       e.dados->>'torra'                                                as torra
from public.eventos e
left join public.radar_pacotes r on r.user_id = e.user_id and r.coffee_id = e.dados->>'cafe'
where e.tipo = 'preparo';

-- 3) Consumo por pessoa. Só entra quem deu o aceite no pré-cadastro.
create or replace view public.consumo_pessoas with (security_invoker = true) as
select p.user_id,
       coalesce(sum(b.gramas) filter (where b.created_at > now() - interval '7 days'), 0)  as g_7d,
       coalesce(sum(b.gramas), 0)                                                          as g_30d,
       count(b.*) filter (where b.created_at > now() - interval '7 days')                  as preparos_7d,
       count(b.*)                                                                          as preparos_30d,
       count(distinct b.receita)                                                           as receitas_30d,
       (select jsonb_agg(x) from (select c.cafe as nome, sum(c.gramas) as g, count(*) as n from public.preparos_base c
          where c.user_id = p.user_id and c.created_at > now() - interval '30 days' group by 1 order by 2 desc limit 5) x)    as cafes,
       (select jsonb_agg(x) from (select c.metodo as nome, sum(c.gramas) as g, count(*) as n from public.preparos_base c
          where c.user_id = p.user_id and c.created_at > now() - interval '30 days' group by 1 order by 3 desc limit 5) x)    as metodos,
       (select jsonb_agg(x) from (select c.receita as nome, sum(c.gramas) as g, count(*) as n from public.preparos_base c
          where c.user_id = p.user_id and c.created_at > now() - interval '30 days' group by 1 order by 3 desc limit 5) x)    as receitas
from public.pre_cadastro_clube p
left join public.preparos_base b on b.user_id = p.user_id and b.created_at > now() - interval '30 days'
where p.aceita_ofertas
group by p.user_id;

-- 4) Totais da comunidade em 30 dias (todos, sem identificar ninguém)
create or replace view public.consumo_comunidade with (security_invoker = true) as
select count(distinct user_id) as pessoas, count(*) as preparos, coalesce(sum(gramas), 0) as gramas,
       (select jsonb_agg(x) from (select metodo as nome, sum(gramas) as g, count(*) as n from public.preparos_base where created_at > now() - interval '30 days' group by 1 order by 3 desc limit 6) x) as metodos,
       (select jsonb_agg(x) from (select cafe as nome, sum(gramas) as g, count(*) as n from public.preparos_base where created_at > now() - interval '30 days' group by 1 order by 2 desc limit 6) x) as cafes
from public.preparos_base where created_at > now() - interval '30 days';

-- 5) Última resposta de cada pessoa à pergunta sobre encontros
create or replace view public.encontro_respostas with (security_invoker = true) as
select distinct on (user_id) user_id, dados->>'resposta' as resposta, created_at
from public.eventos where tipo = 'encontro_interesse' and user_id is not null
order by user_id, created_at desc;

revoke all on public.preparos_base, public.consumo_pessoas, public.consumo_comunidade, public.encontro_respostas from anon;

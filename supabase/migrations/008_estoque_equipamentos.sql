-- Agnus Coffee · 008 · estoque e equipamentos no painel
-- Só adiciona funções e uma visão. O documento user_state continua fechado:
-- a equipe recebe apenas estoque, moedores, métodos e balança.
-- Peso, altura, gestação, fotos e diário nunca saem daqui.

-- 1) Estoque de toda a comunidade, sem dizer de quem é (uma casa conta uma vez)
create or replace function public.estoque_comunidade()
returns table (cafe_id text, marca text, nome text, pais text, regiao text, torra text, processo text, perfil text, gramas numeric, total numeric)
language sql stable security definer set search_path = public as $$
  with u as (
    select distinct on (coalesce(nullif(state->>'casaId',''), user_id::text)) state
    from user_state where public.is_admin()
    order by coalesce(nullif(state->>'casaId',''), user_id::text), updated_at desc)
  select s.id, c.v->>'brand', c.v->>'name', c.v->>'country', c.v->>'region',
         c.v->>'roast', c.v->>'process', c.v->>'profile',
         case when jsonb_typeof(s.v->'left')  = 'number' then greatest((s.v->>'left')::numeric, 0)  else 0 end,
         case when jsonb_typeof(s.v->'total') = 'number' then greatest((s.v->>'total')::numeric, 0) else 0 end
  from u
  cross join lateral jsonb_each(case when jsonb_typeof(u.state->'stock') = 'object' then u.state->'stock' else '{}'::jsonb end) s(id, v)
  left join lateral (
    select x as v from jsonb_array_elements(case when jsonb_typeof(u.state->'myCoffees') = 'array' then u.state->'myCoffees' else '[]'::jsonb end) x
    where x->>'id' = s.id limit 1) c on true
  where jsonb_typeof(s.v) = 'object';
$$;

-- 2) Equipamentos da comunidade, só contagem
create or replace function public.equipamentos_comunidade()
returns table (tipo text, nome text, pessoas bigint)
language sql stable security definer set search_path = public as $$
  with u as (select user_id, state from user_state where public.is_admin())
  select 'pessoas', 'total', count(*) from u
  union all
  select 'moedor', coalesce(nullif(g->>'name',''), 'Outro'), count(distinct user_id)
    from u cross join lateral jsonb_array_elements(case when jsonb_typeof(state->'grinders') = 'array' then state->'grinders' else '[]'::jsonb end) g group by 2
  union all
  select 'sem_moedor', 'sem', count(*) from u
    where jsonb_typeof(state->'grinders') is distinct from 'array' or state->'grinders' = '[]'::jsonb
  union all
  select 'metodo', m, count(distinct user_id)
    from u cross join lateral jsonb_array_elements_text(case when jsonb_typeof(state->'methods') = 'array' then state->'methods' else '[]'::jsonb end) m group by 2
  union all
  select 'balanca', coalesce(state->>'scale', '?'), count(*) from u group by 2;
$$;

-- 3) Estoque e equipamentos por pessoa: só quem aceitou a versão do texto que cita estoque
create or replace function public.inventario_pessoas()
returns table (user_id uuid, moedores jsonb, metodos jsonb, balanca text, estoque jsonb, atualizado timestamptz)
language sql stable security definer set search_path = public as $$
  select s.user_id,
         (select coalesce(jsonb_agg(g->>'name'), '[]'::jsonb) from jsonb_array_elements(case when jsonb_typeof(s.state->'grinders') = 'array' then s.state->'grinders' else '[]'::jsonb end) g),
         case when jsonb_typeof(s.state->'methods') = 'array' then s.state->'methods' else '[]'::jsonb end,
         s.state->>'scale',
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'cafe_id', k.id, 'marca', c.v->>'brand', 'nome', c.v->>'name', 'pais', c.v->>'country', 'regiao', c.v->>'region',
                   'torra', c.v->>'roast', 'processo', c.v->>'process', 'perfil', c.v->>'profile',
                   'gramas', case when jsonb_typeof(k.v->'left')  = 'number' then greatest((k.v->>'left')::numeric, 0)  else 0 end,
                   'total',  case when jsonb_typeof(k.v->'total') = 'number' then greatest((k.v->>'total')::numeric, 0) else 0 end)), '[]'::jsonb)
            from jsonb_each(case when jsonb_typeof(s.state->'stock') = 'object' then s.state->'stock' else '{}'::jsonb end) k(id, v)
            left join lateral (
              select x as v from jsonb_array_elements(case when jsonb_typeof(s.state->'myCoffees') = 'array' then s.state->'myCoffees' else '[]'::jsonb end) x
              where x->>'id' = k.id limit 1) c on true
            where jsonb_typeof(k.v) = 'object'),
         s.updated_at
  from user_state s
  join pre_cadastro_clube p on p.user_id = s.user_id and p.aceita_ofertas and p.aceite_versao >= '2026-12-22.2'
  where public.is_admin();
$$;

revoke execute on function public.estoque_comunidade(), public.equipamentos_comunidade(), public.inventario_pessoas() from public, anon;
grant execute on function public.estoque_comunidade(), public.equipamentos_comunidade(), public.inventario_pessoas() to authenticated;

-- 4) Café preparado por semana
create or replace view public.consumo_semanas with (security_invoker = true) as
select date_trunc('week', created_at at time zone 'America/Sao_Paulo')::date as semana,
       sum(gramas) as gramas, count(*) as preparos, count(distinct user_id) as pessoas
from public.preparos_base where created_at > now() - interval '10 weeks'
group by 1 order by 1;
revoke all on public.consumo_semanas from anon;

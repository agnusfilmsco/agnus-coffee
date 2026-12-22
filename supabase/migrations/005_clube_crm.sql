-- Agnus Coffee · 005 · pré-cadastro completo, gosto por pessoa e funil de empresas
-- Só adiciona colunas, uma tabela e uma visão. Nada existente é apagado.

-- 1) Pré-cadastro do clube: contato, equipamento, gosto e aceite
alter table public.pre_cadastro_clube
  add column if not exists whatsapp         text,
  add column if not exists metodos          text[] not null default '{}',
  add column if not exists espresso         text,          -- nao | tem | quer
  add column if not exists moedor           text,          -- nao | manual | eletrico
  add column if not exists torra            text,          -- clara | media | escura | nao_sei
  add column if not exists sabores          text[] not null default '{}',
  add column if not exists aceita_ofertas   boolean not null default false,
  add column if not exists aceite_em        timestamptz,   -- preenchido pelo banco
  add column if not exists aceite_versao    text,          -- versão da política aceita
  add column if not exists updated_at       timestamptz not null default now();

alter table public.pre_cadastro_clube drop constraint if exists pre_cadastro_valores;
alter table public.pre_cadastro_clube add constraint pre_cadastro_valores check (
  (espresso is null or espresso in ('nao','tem','quer')) and
  (moedor   is null or moedor   in ('nao','manual','eletrico')) and
  (torra    is null or torra    in ('clara','media','escura','nao_sei')) and
  (whatsapp is null or whatsapp ~ '^[0-9]{10,15}$'));

-- A data do aceite vem do servidor. Retirar o aceite limpa a data.
create or replace function public.pre_cadastro_carimbo()
returns trigger language plpgsql set search_path = public as $$
begin
  new.updated_at := now();
  if not new.aceita_ofertas then
    new.aceite_em := null; new.aceite_versao := null;
  elsif tg_op = 'INSERT' then
    new.aceite_em := now();
  elsif not old.aceita_ofertas or new.aceite_versao is distinct from old.aceite_versao then
    new.aceite_em := now();
  else
    new.aceite_em := old.aceite_em;
  end if;
  return new;
end $$;
drop trigger if exists pre_cadastro_carimbo on public.pre_cadastro_clube;
create trigger pre_cadastro_carimbo before insert or update on public.pre_cadastro_clube
  for each row execute function public.pre_cadastro_carimbo();

-- 2) Funil de empresas do clube (só a equipe vê)
create table if not exists public.empresas (
  id            uuid primary key default gen_random_uuid(),
  nome          text not null,
  cidade        text,
  contato       text,
  whatsapp      text,
  email         text,
  instagram     text,
  site          text,
  cafe          text,                                   -- café pensado para a caixa
  etapa         text not null default 'contatar'
                check (etapa in ('contatar','conversa','amostra','fechada','descartada')),
  mes_caixa     text check (mes_caixa is null or mes_caixa ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
  proximo_passo text,
  proximo_em    date,
  observacoes   text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create unique index if not exists empresas_nome_idx on public.empresas (lower(nome));
alter table public.empresas enable row level security;
drop policy if exists "empresas: equipe" on public.empresas;
create policy "empresas: equipe" on public.empresas for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
revoke all on public.empresas from anon;

-- 3) O que cada pessoa usa de verdade, a partir dos preparos.
--    Só entra quem deu o aceite no pré-cadastro. Vale a regra das tabelas (equipe).
create or replace view public.gosto_pessoas with (security_invoker = true) as
select e.user_id,
       count(*)                                                              as preparos,
       count(*) filter (where e.created_at > now() - interval '30 days')     as preparos_30d,
       mode() within group (order by e.dados->>'metodo')                     as metodo,
       mode() within group (order by e.dados->>'torra')                      as torra,
       mode() within group (order by e.dados->>'moedor')                     as moedor,
       round(avg(case when jsonb_typeof(e.dados->'moagem_nivel') = 'number' then (e.dados->>'moagem_nivel')::numeric end), 1) as moagem_nivel,
       round(avg(case when jsonb_typeof(e.dados->'dose') = 'number' then (e.dados->>'dose')::numeric end), 1) as dose_media,
       round(avg(case when jsonb_typeof(e.dados->'nota') = 'number' then (e.dados->>'nota')::numeric end), 1) as nota_media,
       max(e.created_at)                                                     as ultimo_preparo
from public.eventos e
join public.pre_cadastro_clube p on p.user_id = e.user_id and p.aceita_ofertas
where e.tipo = 'preparo'
group by e.user_id;
revoke all on public.gosto_pessoas from anon;

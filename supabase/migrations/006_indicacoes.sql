-- Agnus Coffee · 006 · fase de indicações (antes das parcerias)
-- Só adiciona colunas e uma tabela. Nada existente é apagado.

-- Loja só indicada x parceria fechada, e se o link paga comissão
alter table public.parceiros
  add column if not exists tipo     text not null default 'indicacao',   -- indicacao | parceria
  add column if not exists afiliado boolean not null default false;
alter table public.parceiros drop constraint if exists parceiros_tipo;
alter table public.parceiros add constraint parceiros_tipo check (tipo in ('indicacao','parceria'));
update public.parceiros set tipo = 'parceria' where slug = 'agnus-coffee';

-- Cada café indicado para uma pessoa, e o que aconteceu depois (só equipe)
create table if not exists public.indicacoes (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  empresa_id  uuid not null references public.empresas(id) on delete cascade,
  cafe        text,
  link        text,
  comprou     boolean,                                  -- null = ainda não sei
  gostou      boolean,
  comentario  text,
  created_at  timestamptz not null default now()
);
create index if not exists indicacoes_user_idx    on public.indicacoes (user_id);
create index if not exists indicacoes_empresa_idx on public.indicacoes (empresa_id);
alter table public.indicacoes enable row level security;
drop policy if exists "indicacoes: equipe" on public.indicacoes;
create policy "indicacoes: equipe" on public.indicacoes for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
revoke all on public.indicacoes from anon;

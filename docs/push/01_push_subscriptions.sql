-- 01 — Tabela dos aparelhos inscritos (igual à migration 20261209000200 do app v2).
-- Idempotente: pode rodar de novo sem erro. Desfazer: 99_rollback.sql
-- RLS por pessoa: cada um só vê, grava e apaga as PRÓPRIAS linhas. Só a Edge Function
-- (service_role, no servidor) lê todas.

create table if not exists public.push_subscriptions (
  id            uuid primary key default gen_random_uuid(),
  created_at    timestamptz not null default now(),
  ultimo_uso    timestamptz not null default now(),
  auth_user_id  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  endpoint      text not null unique,
  p256dh        text not null,
  auth          text not null,
  user_agent    text
);

create index if not exists push_subscriptions_auth_user_id_idx on public.push_subscriptions (auth_user_id);

alter table public.push_subscriptions enable row level security;
revoke all on public.push_subscriptions from anon;
revoke truncate, references, trigger on public.push_subscriptions from authenticated;
grant select, insert, update, delete on public.push_subscriptions to authenticated;

drop policy if exists push_select_proprio on public.push_subscriptions;
create policy push_select_proprio on public.push_subscriptions for select to authenticated
  using (auth_user_id = auth.uid());

drop policy if exists push_insert_proprio on public.push_subscriptions;
create policy push_insert_proprio on public.push_subscriptions for insert to authenticated
  with check (auth_user_id = auth.uid());

drop policy if exists push_update_proprio on public.push_subscriptions;
create policy push_update_proprio on public.push_subscriptions for update to authenticated
  using (auth_user_id = auth.uid()) with check (auth_user_id = auth.uid());

drop policy if exists push_delete_proprio on public.push_subscriptions;
create policy push_delete_proprio on public.push_subscriptions for delete to authenticated
  using (auth_user_id = auth.uid());

-- Conferência (esperado: rls = true e 4 policies)
select relrowsecurity as rls from pg_class where oid = 'public.push_subscriptions'::regclass;
select policyname, cmd from pg_policies where tablename = 'push_subscriptions' order by policyname;

-- SÓ PARA O SUPABASE LOCAL (Docker do v2). NUNCA rodar em produção.
-- O banco local só tem equipe, montagem_treinos e push_subscriptions. O app antigo também lê
-- config, eventos e rodizios ao abrir e lê a equipe com a anon key (como em produção, onde a
-- equipe tem a policy anon_all_equipe). Sem isto: faixa de erro de conexão e lista de
-- professores vazia no "Novo treino". Desfazer: scripts/stubs-locais-desfazer.sql
create table if not exists public.config (id uuid primary key default gen_random_uuid(), empresa_nome text, empresa_short text);
create table if not exists public.eventos (id uuid primary key default gen_random_uuid(), data date, created_at timestamptz default now());
create table if not exists public.rodizios (id uuid primary key default gen_random_uuid(), data_inicio date, created_at timestamptz default now());
grant select on public.config, public.eventos, public.rodizios to anon, authenticated;
-- leitura da equipe pela anon key, só SELECT (produção tem ALL; aqui basta ler)
grant select on public.equipe to anon;
drop policy if exists stub_anon_le_equipe on public.equipe;
create policy stub_anon_le_equipe on public.equipe for select to anon using (true);

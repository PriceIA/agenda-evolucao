-- Desfaz scripts/stubs-locais.sql no Supabase LOCAL.
drop policy if exists stub_anon_le_equipe on public.equipe;
revoke select on public.equipe from anon;
drop table if exists public.config, public.eventos, public.rodizios;

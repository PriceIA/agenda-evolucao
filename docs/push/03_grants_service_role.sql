-- 03 — Permissões da Edge Function (service_role) nas tabelas que ela lê.
-- Achado em 2026-12-10: em produção a `equipe` não tem grant para service_role (a função
-- respondia "permission denied for table equipe"). service_role ignora RLS, mas NÃO ignora grant.
-- Idempotente. Desfazer: ver o fim de 99_rollback.sql

-- antes (registro)
select table_name, string_agg(privilege_type, ', ' order by privilege_type) as service_role_tem
  from information_schema.role_table_grants
 where table_schema = 'public' and grantee = 'service_role'
   and table_name in ('equipe', 'push_subscriptions')
 group by table_name;

grant select on public.equipe to service_role;                                   -- descobrir o login do professor
grant select, update, delete on public.push_subscriptions to service_role;       -- ler aparelhos, marcar uso, limpar mortos

-- depois (esperado: equipe com SELECT; push_subscriptions com DELETE, SELECT, UPDATE)
select table_name, string_agg(privilege_type, ', ' order by privilege_type) as service_role_tem
  from information_schema.role_table_grants
 where table_schema = 'public' and grantee = 'service_role'
   and table_name in ('equipe', 'push_subscriptions')
 group by table_name;

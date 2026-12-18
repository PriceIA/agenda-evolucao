-- 03 — Permissão da função agendar-cortesia (service_role) nas tabelas novas.
-- Achado em 17/12 no teste: "Academia não encontrada". O service_role ignora RLS, mas NÃO ignora grant,
-- e as tabelas novas nasceram sem ele (mesmo caso do docs/push/03). Idempotente. Não mexe em dados.
grant select on public.academias, public.cortesia_grade, public.cortesia_feriados to service_role;
grant select, insert on public.leads_cortesia to service_role;

-- conferência (esperado: academias, cortesia_feriados, cortesia_grade = SELECT; leads_cortesia = INSERT, SELECT)
select table_name, string_agg(privilege_type, ', ' order by privilege_type) as service_role_tem
  from information_schema.role_table_grants
 where table_schema = 'public' and grantee = 'service_role'
   and table_name in ('academias','cortesia_grade','cortesia_feriados','leads_cortesia')
 group by table_name order by 1;

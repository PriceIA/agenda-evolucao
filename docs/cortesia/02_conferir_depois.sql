-- PASSO 3 — SÓ LEITURA. Confere se o passo 2 ficou certo.
-- Esperado: 6 linhas, todas com rls = true
select relname as tabela, relrowsecurity as rls from pg_class
 where relnamespace = 'public'::regnamespace
   and relname in ('academias','cortesia_grade','cortesia_feriados','leads_cortesia','leads_historico','cortesia_resumo_mensal')
 order by 1;
-- Esperado: 23 horários na grade, 1 academia, e todos da equipe com academia
select (select count(*) from public.cortesia_grade) as horarios,
       (select count(*) from public.academias) as academias,
       (select count(*) from public.equipe where academia_id is null) as equipe_sem_academia;
-- Esperado: 6 linhas: Felipe Polenta e Leonardo Neves (gestor) + a recepção ativa. Brunão e Gilandrey NÃO.
select e.nome, e.perfil from public.equipe e
 where e.ativo and (e.perfil = 'recepcao' or e.id in (select equipe_id from public.cortesia_acesso))
 order by e.perfil, e.nome;
-- Esperado: false e false (visitante anônimo NÃO lê nem grava leads)
select has_table_privilege('anon','public.leads_cortesia','select') as anon_le,
       has_table_privilege('anon','public.leads_cortesia','insert') as anon_grava;
-- Esperado: 1 linha (limpeza diária agendada)
select jobname, schedule from cron.job where jobname = 'limpar-leads-cortesia';

-- DESFAZER o passo 2. Apaga as tabelas da aula cortesia E TODOS OS AGENDAMENTOS já feitos.
-- Antes: tire o site do ar no Netlify (senão a página mostra erro ao agendar).
begin;
do $$ begin
  if exists (select 1 from pg_extension where extname='pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'limpar-leads-cortesia';
  end if;
end $$;
drop view if exists public.leads_cortesia_professor, public.cortesia_resumo_dia;
drop table if exists public.leads_historico, public.leads_cortesia, public.cortesia_resumo_mensal,
  public.cortesia_feriados, public.cortesia_grade cascade;
drop function if exists public.limpar_leads_cortesia(), public.leads_registrar_historico(),
  public.leads_definir_apagar_em();
alter table public.equipe drop column if exists academia_id;
drop table if exists public.cortesia_acesso;
drop table if exists public.academias;
drop function if exists public.cortesia_minha_academia_id(), public.cortesia_meu_perfil(), public.cortesia_meu_id(), public.cortesia_ve_leads();
commit;

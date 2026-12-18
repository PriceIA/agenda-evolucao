-- PASSO 1 — SÓ LEITURA. Não muda nada. Cole no SQL Editor de PRODUÇÃO e clique em Run.

-- 1) A tabela equipe tem o que a aula cortesia precisa.
--    Esperado: 4 linhas (id = uuid, auth_user_id = uuid, perfil = text, ativo = boolean)
select column_name, data_type from information_schema.columns
 where table_schema = 'public' and table_name = 'equipe'
   and column_name in ('id', 'auth_user_id', 'perfil', 'ativo')
 order by column_name;

-- 2) Nada da aula cortesia existe ainda. Esperado: tudo false e 0.
select to_regclass('public.academias')       is not null as ja_tem_academias,
       to_regclass('public.leads_cortesia')  is not null as ja_tem_leads,
       (select count(*) from information_schema.columns
         where table_schema='public' and table_name='equipe' and column_name='academia_id') as equipe_ja_tem_academia_id,
       (select count(*) from pg_proc where proname like 'cortesia\_%') as funcoes_cortesia;

-- 3) Quem vai poder ver os leads (nome e WhatsApp): só recepção e gestor ativos.
select nome, perfil from public.equipe
 where ativo and perfil in ('recepcao','gestor') order by perfil, nome;

-- 00 — SÓ LEITURA. Rode no SQL Editor de PRODUÇÃO antes do 01 e guarde o resultado.

-- 1) equipe.id é uuid e existem auth_user_id/perfil/ativo (esperado: 4 linhas, id = uuid)
select column_name, data_type from information_schema.columns
 where table_schema = 'public' and table_name = 'equipe'
   and column_name in ('id', 'auth_user_id', 'perfil', 'ativo');

-- 2) Nada do ponto existe ainda (esperado: tudo false / 0)
select to_regclass('public.ponto_registros') is not null as ja_existe_registros;
select count(*) as funcoes_ponto from pg_proc where proname like 'ponto\_%';
select count(*) as bucket_ponto from storage.buckets where id = 'ponto-fotos';

-- 3) Quem é gestor hoje (são estas pessoas que vão ver salários e o relatório)
select nome, perfil, ativo from public.equipe where perfil = 'gestor' order by nome;

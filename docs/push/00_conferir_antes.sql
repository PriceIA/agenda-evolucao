-- 00 — SÓ LEITURA. Rode no SQL Editor de PRODUÇÃO e guarde o resultado (print ou cópia).
-- Nada aqui altera o banco.

-- 1) Extensões: pg_net precisa estar disponível; vault (supabase_vault) instalada
select name, default_version, installed_version
  from pg_available_extensions
 where name in ('pg_net', 'supabase_vault');

-- 2) Gatilhos que já existem em montagem_treinos (esperado: nenhum chamado notificar_treino_novo)
select tgname, pg_get_triggerdef(t.oid)
  from pg_trigger t
 where tgrelid = 'public.montagem_treinos'::regclass and not tgisinternal;

-- 3) Policies atuais de montagem_treinos (só para registro; não mudam)
select policyname, cmd, roles from pg_policies
 where schemaname = 'public' and tablename = 'montagem_treinos' order by policyname;

-- 4) push_subscriptions já existe? (esperado: false)
select to_regclass('public.push_subscriptions') is not null as push_subscriptions_existe;

-- 5) A função do gatilho já existe? (esperado: false)
select exists (select 1 from pg_proc where proname = 'tg_notificar_treino_novo') as funcao_existe;

-- 6) Segredos do Vault já criados? (esperado: 0 antes do passo do Vault, 2 depois)
select name from vault.secrets where name in ('notificar_treino_url', 'notificar_treino_secret');

-- 7) Grants da equipe (a função lê a equipe com service_role; confira que existe auth_user_id)
select grantee, string_agg(privilege_type, ', ' order by privilege_type)
  from information_schema.role_table_grants
 where table_schema = 'public' and table_name = 'equipe' group by grantee;
select column_name from information_schema.columns
 where table_schema = 'public' and table_name = 'equipe' and column_name in ('id', 'auth_user_id', 'nome', 'ativo', 'perfil');

-- 8) Professores com login (são eles que podem ligar os avisos)
select count(*) filter (where auth_user_id is not null) as com_login, count(*) as total
  from public.equipe where perfil = 'professor' and ativo;

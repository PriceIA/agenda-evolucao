-- 02 — Gatilho: treino pendente cadastrado → chama a Edge Function notificar-treino.
-- Igual às migrations 20261209000300 + 20261210000400 do app v2 (espera até 15 s).
-- ANTES: a função notificar-treino publicada e os 2 segredos do Vault criados (PRODUCAO.md).
-- Idempotente. Desfazer: 99_rollback.sql
-- pg_net é assíncrono: o INSERT do treino não espera o aviso e não falha se o aviso falhar.

create extension if not exists pg_net with schema extensions;

create or replace function public.tg_notificar_treino_novo()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_url    text;
  v_secret text;
begin
  if new.status <> 'pendente' then
    return new;
  end if;

  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'notificar_treino_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notificar_treino_secret';

  if v_url is null or v_secret is null then
    raise warning 'notificar-treino: segredos do Vault ausentes; notificação não enviada (treino %)', new.id;
    return new;
  end if;

  perform net.http_post(
    url     := v_url,
    headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret', v_secret),
    body    := jsonb_build_object('type','INSERT','table','montagem_treinos','record', to_jsonb(new)),
    timeout_milliseconds := 15000
  );
  return new;
end;
$$;

revoke all on function public.tg_notificar_treino_novo() from public, anon, authenticated;

drop trigger if exists notificar_treino_novo on public.montagem_treinos;
create trigger notificar_treino_novo
  after insert on public.montagem_treinos
  for each row execute function public.tg_notificar_treino_novo();

-- Conferência (esperado: 1 linha)
select tgname from pg_trigger where tgrelid = 'public.montagem_treinos'::regclass and tgname = 'notificar_treino_novo';

-- 04 — Lembrete diário ao professor: treino PENDENTE a cada 3 dias desde o dia em que a recepção
-- cadastrou (created_at no fuso de São Paulo), às 9h (12:00 UTC; o Brasil não tem horário de verão).
-- Repete até o treino sair de 'pendente'. Reaproveita a Edge Function notificar-treino
-- (campo lembrete_dias = "pendente há N dias"; ela precisa estar na versão com lembrete).
-- ANTES: 01, 02 e 03 aplicados; extensão pg_cron disponível. Idempotente. Desfazer: 99_rollback.sql
--
-- PONTO DE CORTE: só treinos cadastrados a partir de `v_desde` entram (evita, no 1º dia, uma rajada
-- de lembretes de pedidos antigos esquecidos). Para incluir os antigos, troque a data e rode de novo.

create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;

create or replace function public.enviar_lembretes_treino(p_hoje date default null)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_desde  date := date '2026-12-11';  -- ponto de corte (ver acima)
  v_hoje   date := coalesce(p_hoje, (now() at time zone 'America/Sao_Paulo')::date);
  v_url    text;
  v_secret text;
  v_qtd    integer := 0;
  t        record;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'notificar_treino_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notificar_treino_secret';
  if v_url is null or v_secret is null then
    raise warning 'lembrete de treino: segredos do Vault ausentes; nada enviado';
    return 0;
  end if;

  for t in
    select m.*, v_hoje - (m.created_at at time zone 'America/Sao_Paulo')::date as dias
      from public.montagem_treinos m
     where m.status = 'pendente'
       and (m.created_at at time zone 'America/Sao_Paulo')::date >= v_desde
  loop
    if t.dias > 0 and t.dias % 3 = 0 then
      perform net.http_post(
        url     := v_url,
        headers := jsonb_build_object('Content-Type','application/json','x-webhook-secret', v_secret),
        body    := jsonb_build_object('type','LEMBRETE','table','montagem_treinos',
                                      'record', to_jsonb(t) - 'dias', 'lembrete_dias', t.dias),
        timeout_milliseconds := 15000
      );
      v_qtd := v_qtd + 1;
    end if;
  end loop;
  return v_qtd;  -- quantos lembretes foram pedidos hoje
end;
$$;

revoke all on function public.enviar_lembretes_treino(date) from public, anon, authenticated;

-- Agenda diária (reagendar com o mesmo nome substitui o anterior)
select cron.schedule('lembrete-treinos-9h', '0 12 * * *', $$select public.enviar_lembretes_treino()$$);

-- Conferência (esperado: 1 linha, 0 12 * * *)
select jobname, schedule, active from cron.job where jobname = 'lembrete-treinos-9h';

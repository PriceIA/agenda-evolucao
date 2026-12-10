-- 05 — "Cancelar pedido" de treino: quem cancelou e quando + só recepção/gestor podem cancelar.
-- Pedido do Pedro (10/12/2026). Idempotente. Desfazer: fim de 99_rollback.sql
-- RODAR ANTES de publicar o site com o botão (o site novo lê as colunas novas).
--
-- Quem grava cancelado_por/cancelado_em é o BANCO (gatilho), não o navegador: não dá para forjar.
-- Professor NÃO cancela: a policy de UPDATE deixa o professor mexer nas linhas dele (para marcar
-- montado), então a barreira do cancelamento fica neste gatilho.

alter table public.montagem_treinos
  add column if not exists cancelado_por uuid references public.equipe(id) on delete set null,
  add column if not exists cancelado_em  timestamptz;

create or replace function public.tg_treino_cancelamento()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_id     uuid;
  v_perfil text;
begin
  if new.status = 'cancelado' and old.status is distinct from 'cancelado' then
    -- auth.uid() nulo = painel/SQL do administrador (sem usuário do app): deixa passar.
    if auth.uid() is not null then
      select id, perfil into v_id, v_perfil from public.equipe where auth_user_id = auth.uid();
      if v_perfil is null or v_perfil not in ('recepcao', 'gestor') then
        raise exception 'Só a recepção ou o gestor podem cancelar pedidos de treino.' using errcode = '42501';
      end if;
    end if;
    new.cancelado_por := v_id;
    new.cancelado_em  := now();
  elsif new.status is distinct from 'cancelado' then
    new.cancelado_por := null;
    new.cancelado_em  := null;
  end if;
  return new;
end;
$$;

revoke all on function public.tg_treino_cancelamento() from public, anon, authenticated;

drop trigger if exists treino_cancelamento on public.montagem_treinos;
create trigger treino_cancelamento
  before update on public.montagem_treinos
  for each row execute function public.tg_treino_cancelamento();

-- Conferência (esperado: 2 colunas e 1 gatilho)
select column_name from information_schema.columns
 where table_schema = 'public' and table_name = 'montagem_treinos' and column_name in ('cancelado_por', 'cancelado_em');
select tgname from pg_trigger where tgrelid = 'public.montagem_treinos'::regclass and tgname = 'treino_cancelamento';

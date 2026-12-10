-- 99 — DESFAZ o aviso de treino novo em produção. Os treinos não são tocados.
-- Ordem: primeiro o gatilho (para de chamar a função), depois a função, depois a tabela.
drop trigger if exists notificar_treino_novo on public.montagem_treinos;
drop function if exists public.tg_notificar_treino_novo();
drop table if exists public.push_subscriptions;  -- apaga as inscrições dos aparelhos
-- Segredos do Vault (opcional):
-- delete from vault.secrets where name in ('notificar_treino_url', 'notificar_treino_secret');
-- A Edge Function: npx supabase functions delete notificar-treino --project-ref indapxewhfobzxnwswhy
-- pg_net fica instalada (outras coisas podem usar; não atrapalha).
-- Grants do 03 (só se quiser voltar exatamente ao estado anterior):
-- revoke select on public.equipe from service_role;
-- Lembrete de 3 em 3 dias (04):
-- select cron.unschedule('lembrete-treinos-9h');
-- drop function if exists public.enviar_lembretes_treino(date);
-- Cancelar pedido (05) — tirar o site com o botão ANTES (ele lê as colunas):
-- drop trigger if exists treino_cancelamento on public.montagem_treinos;
-- drop function if exists public.tg_treino_cancelamento();
-- alter table public.montagem_treinos drop column if exists cancelado_por, drop column if exists cancelado_em;  -- perde "quem cancelou/quando"

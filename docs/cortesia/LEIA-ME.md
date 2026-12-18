# Aula cortesia (site de agendamento + tela no app)

O site público (Netlify, `evolucao-aula-cortesia.netlify.app`) chama a Edge Function `agendar-cortesia`,
que grava em `leads_cortesia`. A tela **Aula cortesia** do app (`#page-cortesia`) lê essas tabelas.
SQL já aplicado em produção em 17/12/2026, nesta ordem: `00_conferir_antes`, `01_cortesia`,
`02_conferir_depois`, `03_grants_funcao`. Desfazer: `99_rollback.sql` (apaga os agendamentos!).

- Quem vê nome e WhatsApp: toda a recepção + quem está em `cortesia_acesso` (Felipe Polenta, Leonardo Neves).
  Para incluir alguém: `insert into public.cortesia_acesso (equipe_id) values ('<id>');`
- Gestor fora da lista vê só `cortesia_resumo_dia` (sem nomes). Professor vê `leads_cortesia_professor` (sem WhatsApp).
- A tela escolhe o modo com `rpc('cortesia_ve_leads')`; quem garante o acesso é o RLS, não o JavaScript.
- A recepção marca veio/faltou/cancelado e fechou/não fechou (colunas liberadas por grant: `status_visita`,
  `resultado`, `plano`, `motivo_nao_fechou`, `atendido_por`). Toda mudança cai em `leads_historico`.
- Dados apagados 90 dias depois da aula (`limpar_leads_cortesia`, pg_cron às 06:00 UTC); fica só o resumo mensal.
- A função precisa dos secrets `IP_SALT` e `SITE_ORIGIN`, e do grant ao `service_role` (03).
- Falta: notificação para a recepção quando entra um agendamento novo.

# Publicar: filtros, cancelar pedido e lembrete de 3 em 3 dias

Branch `feat/filtros-lembrete`. Testado no Supabase local em 10/12/2026 (filtros/cancelar 17/17,
aviso 6/6, lembrete 4/4). A ORDEM IMPORTA: o banco (05) antes do site, senão a aba Treinos do site
novo não carrega (ela lê as colunas novas).

| # | Quem | O quê | Faz o quê | Desfazer |
|---|------|-------|-----------|----------|
| 1 | Claude | republicar a função `notificar-treino` | ganha o modo lembrete; o aviso de treino novo continua igual | republicar a versão anterior (commit a70cc9e) |
| 2 | Pedro (SQL Editor) | `05_cancelar_pedido.sql` | colunas `cancelado_por`/`cancelado_em` + gatilho: só recepção/gestor cancelam e o banco grava quem/quando | fim do `99_rollback.sql` (tirar o site antes) |
| 3 | Pedro (SQL Editor) | conferir `pg_cron`: `select name, installed_version from pg_available_extensions where name='pg_cron';` | só lê | — |
| 4 | Pedro (SQL Editor) | `04_lembrete_3_em_3_dias.sql` | rotina diária 9h: lembrete a cada 3 dias para pendentes cadastrados a partir de 11/12 | `select cron.unschedule('lembrete-treinos-9h');` |
| 5 | Claude | merge na `main` → Vercel publica | filtros, botão "Cancelar pedido", cancelados no relatório | `git revert` do merge |

## Teste de 2 minutos (depois do passo 5)

1. Como recepção: cadastrar "Teste lembrete" para o professor de teste (com avisos ligados) → chega
   "Treino novo para montar".
2. No SQL Editor: `select public.enviar_lembretes_treino(current_date + 3);` → resultado `1` e chega
   "Lembrete: treino para montar · Teste lembrete · pendente há 3 dias".
3. Como recepção: "✖ Cancelar pedido" no "Teste lembrete" → some de Pendentes; aparece em "Cancelados"
   com "por <recepção>"; no relatório (gestor) aparece em "Pedidos cancelados".
4. `select public.enviar_lembretes_treino(current_date + 6);` → `0` (cancelado não recebe lembrete).

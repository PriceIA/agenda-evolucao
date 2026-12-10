# Lembrete de 3 em 3 dias ao professor — plano (AINDA NÃO EM PRODUÇÃO)

Pedido do Pedro (10/12/2026): avisar o professor a cada 3 dias enquanto o treino estiver pendente,
contando do dia em que a recepção cadastrou, às 9h. Sem limite de repetições se não sobrecarregar.
Avisos ao gestor ficam FORA por enquanto (vão virar uma estrutura própria).

## Como funciona

- Rotina diária `pg_cron` às **12:00 UTC = 9h de Brasília** (`lembrete-treinos-9h`).
- Ela chama `public.enviar_lembretes_treino()`: para cada treino `pendente` cadastrado a partir do
  **ponto de corte** (`v_desde`, hoje 11/12/2026), calcula os dias desde o cadastro (`created_at` no
  fuso de São Paulo). Se for 3, 6, 9… manda para a Edge Function `notificar-treino` com `lembrete_dias`.
- A função manda ao professor: **"Lembrete: treino para montar — Fulano · pendente há 6 dias"**.
  O lembrete usa a mesma "etiqueta" do aviso do treino: substitui o anterior em vez de empilhar.
- Marcou como montado → sai de `pendente` → os lembretes param sozinhos.

## Sobrecarga? Não.

Por dia, só ~1/3 dos treinos pendentes recebem lembrete (os que fazem 3, 6, 9… dias). Com dezenas de
pendentes isso são poucas chamadas por dia; o plano grátis do Supabase aguenta centenas de milhares de
chamadas de função por mês. Por isso **sem limite** de repetições, como o Pedro pediu.

Risco real não é técnico: treino que **nunca** vai ser montado (aluno desistiu) recebe lembrete para
sempre, e hoje o app **não tem botão para cancelar nem apagar treino**. Sugestão: um botão
"Cancelar pedido" para recepção/gestor (status `cancelado`, que já existe no banco e já some dos lembretes).

## Arquivos

- `04_lembrete_3_em_3_dias.sql` — cria a rotina (idempotente). Desfazer: fim de `99_rollback.sql`.
- `functions/notificar-treino/index.ts` — versão com `lembrete_dias` (compatível com o aviso de treino novo).

## Testado no Supabase LOCAL (10/12/2026)

- Lógica dos dias (`enviar_lembretes_treino('data')` simulando datas): treino cadastrado em 12/12 →
  14/12 nada, **15/12 lembrete**, 16/12 nada, **18/12 lembrete**; montado e cadastrado antes do corte: nada.
- Ponta a ponta: `node scripts/teste-lembrete-local.mjs` → função 200 com `enviados ≥ 1` e a notificação
  **"Lembrete: treino para montar · pendente há 3 dias"** apareceu no Chrome de teste do Professor A.

## Para ligar em produção (Pedro + Claude, uma etapa por vez)

1. **Claude**: republicar a função `notificar-treino` (versão com lembrete) — o aviso de treino novo continua igual.
2. **Pedro** (SQL Editor): conferir `select name, installed_version from pg_available_extensions where name = 'pg_cron';`
   (no painel também dá para ligar em Integrations → Cron).
3. **Pedro**: rodar `04_lembrete_3_em_3_dias.sql`. Esperado no fim: 1 linha `lembrete-treinos-9h | 0 12 * * *`.
4. Teste sem esperar 3 dias: `select public.enviar_lembretes_treino(current_date + 3);` com um treino
   pendente de teste cadastrado hoje → o professor de teste recebe "pendente há 3 dias".
5. Ver execuções: `select * from cron.job_run_details order by start_time desc limit 5;`

## A decidir

- **Pedidos antigos**: com o corte em 11/12, os pendentes antigos (ex.: de agosto) **não** recebem lembrete.
  Para incluí-los, mudar `v_desde` (no 1º dia sai um lembrete para cada antigo que "cair" no múltiplo de 3).
- Botão "Cancelar pedido" (ver risco acima).

# Aviso de treino novo — como ligar em PRODUÇÃO (passo a passo)

Nada disto foi executado. Tudo aqui é feito **pelo Pedro/Felipe**, **uma etapa por vez**,
conferindo o resultado antes de seguir. Se algo der diferente do esperado: **pare** e use o
`99_rollback.sql`.

Projeto de produção: `indapxewhfobzxnwswhy` · App: https://agenda-evolucao.vercel.app

## O que você precisa ter em mãos

- Acesso ao painel do Supabase de produção (SQL Editor).
- Um **access token** do Supabase (painel → Account → Access Tokens), para o CLI publicar a função.
- Node instalado (já tem) e esta pasta do app antigo, na branch `feat/push-treino-novo`.
- Um **professor de teste** com login em produção (ou você mesmo com perfil professor) e um
  celular/PC para receber o aviso.

## Como funciona (resumo)

Recepção cadastra treino → gatilho no banco (`notificar_treino_novo`, via pg_net) → Edge Function
`notificar-treino` → serviço de push (Google/Apple) → `sw.js` mostra o aviso no aparelho do professor.

## Passo 1 — Gerar as chaves NOVAS de produção (no seu PC)

```powershell
node docs/push/gerar-vapid.mjs
```

Sai duas coisas:

- `VAPID_KEYS_JSON=...` → **SEGREDO** (vai só para o Supabase, passo 3). Não cole em chat nem em arquivo do git.
- a chave **pública** (a linha `VITE_VAPID_PUBLIC_KEY=...`, só o valor) → vai no `index.html` (passo 7).

Gere também um segredo do webhook (uma senha longa qualquer):

```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('base64url'))"
```

Guarde os dois num lugar seguro (gerenciador de senhas). **Não troque as chaves VAPID depois**:
trocar desliga os avisos de todo mundo (cada um teria que ligar de novo).

## Passo 2 — Conferir o banco ANTES (só leitura)

No SQL Editor de produção, rode `docs/push/00_conferir_antes.sql` e guarde o resultado.
Esperado: `pg_net` disponível, nenhum gatilho `notificar_treino_novo`, `push_subscriptions_existe = false`,
`funcao_existe = false`, nenhum segredo, e a `equipe` com a coluna `auth_user_id`.

## Passo 3 — Publicar a Edge Function

Numa pasta de trabalho separada (para não misturar com o app v2):

```powershell
mkdir C:\Projetos\push-producao\supabase\functions\notificar-treino
copy docs\push\functions\notificar-treino\index.ts C:\Projetos\push-producao\supabase\functions\notificar-treino\
cd C:\Projetos\push-producao
npx supabase@3.5.0 login
npx supabase@3.5.0 init
```

Crie o arquivo `C:\Projetos\push-producao\segredos.env` (fora de qualquer repositório) com 3 linhas:

```
VAPID_KEYS_JSON=<o JSON do passo 1, numa linha só>
WEBHOOK_SECRET=<o segredo do webhook do passo 1>
VAPID_CONTATO=mailto:<um e-mail da academia>
```

Depois:

```powershell
npx supabase@3.5.0 secrets set --env-file segredos.env --project-ref indapxewhfobzxnwswhy
npx supabase@3.5.0 functions deploy notificar-treino --no-verify-jwt --project-ref indapxewhfobzxnwswhy
```

`--no-verify-jwt` porque quem chama é o banco, não um usuário logado; a proteção é o `WEBHOOK_SECRET`.
Apague o `segredos.env` depois (ou guarde no gerenciador de senhas).

Conferir: painel → Edge Functions → `notificar-treino` aparece. Teste rápido (deve responder **401**, segredo errado):

```powershell
curl.exe -i -X POST https://indapxewhfobzxnwswhy.supabase.co/functions/v1/notificar-treino -H "x-webhook-secret: errado" -d "{}"
```

## Passo 4 — Criar os 2 segredos do Vault (SQL Editor de produção)

```sql
select vault.create_secret('https://indapxewhfobzxnwswhy.supabase.co/functions/v1/notificar-treino', 'notificar_treino_url');
select vault.create_secret('<o MESMO WEBHOOK_SECRET do passo 3>', 'notificar_treino_secret');
-- conferir (esperado: 2 linhas)
select name from vault.secrets where name in ('notificar_treino_url', 'notificar_treino_secret');
```

## Passo 5 — Criar a tabela dos aparelhos

Rode `docs/push/01_push_subscriptions.sql`. Esperado no fim: `rls = true` e 4 policies.

## Passo 6 — Criar o gatilho

Rode `docs/push/02_trigger_notificar_treino.sql`. Esperado no fim: 1 linha `notificar_treino_novo`.

Depois rode `docs/push/03_grants_service_role.sql` (a função precisa ler a `equipe`; em produção faltava esse grant).
A partir daqui, todo treino **pendente** cadastrado tenta avisar o professor (quem não ligou os
avisos simplesmente não recebe nada; o cadastro nunca falha por causa disso).

## Passo 7 — Pôr a chave pública no app e publicar

No `index.html`, troque o valor de `VAPID_PUBLIC_KEY` (hoje `COLOQUE_AQUI_A_CHAVE_PUBLICA_VAPID_DE_PRODUCAO`)
pela chave **pública** do passo 1. Commit, merge na `main` e a Vercel publica. Junto vão `sw.js`,
`manifest.webmanifest` e os ícones `icone-180/192/512.png` (precisam estar na raiz do site).

## Passo 8 — Testar com o professor de teste

1. Entre no app como o professor de teste → aba **Treinos** → cartão **Avisos de treino novo** → **Ligar avisos** → Permitir.
   - iPhone: antes, Safari → Compartilhar → **Adicionar à Tela de Início**, e abra pelo ícone (iOS 16.4+).
2. Confira no SQL Editor: `select count(*) from public.push_subscriptions;` (subiu 1).
3. Em outro aparelho, entre como recepção e cadastre um treino de teste para esse professor.
4. O aviso "Treino novo para montar" deve chegar em poucos segundos. Tocar nele abre a aba Treinos.
5. Se não chegou, veja a resposta da função:
   ```sql
   select id, status_code, content, error_msg, created as quando
     from net._http_response order by id desc limit 5;
   ```
   `200 {"enviados":1,...}` = saiu do servidor (o problema está no aparelho: permissão, modo economia,
   iPhone fora da Tela de Início). `401` = segredo do Vault ≠ `WEBHOOK_SECRET`. `enviados:0` com
   `motivo` = leia o motivo (ex.: professor sem aparelho inscrito).
6. Apague o treino de teste pela tela (recepção/gestor).

## Como desfazer

Rode `docs/push/99_rollback.sql` (tira o gatilho, a função e a tabela; os treinos não mudam).
Se quiser, apague a função: `npx supabase@3.5.0 functions delete notificar-treino --project-ref indapxewhfobzxnwswhy`.
No app, voltar o commit do push (o cartão some; o `sw.js` pode ficar, ele não guarda cache).

## Regras (do projeto)

- SELECT antes de alterar (passo 2), rollback escrito (99), uma etapa por vez com conferência.
- Chave VAPID privada e `WEBHOOK_SECRET` nunca no front, nunca no git.
- Teste local antes: `node scripts/servidor-teste-push.mjs` + `node scripts/teste-push-local.mjs` (ver `docs/push/TESTE_LOCAL.md`).

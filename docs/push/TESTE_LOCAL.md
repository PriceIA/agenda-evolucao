# Teste LOCAL do aviso de treino novo (sem produção)

Usa o Supabase local do app v2 (Docker, pasta `C:\Projetos\agenda-evolucao-v2`) e os usuários de
teste locais (`profa`, `profb`, `recepteste`, `gestorteste`; senha local fictícia `teste123456`).

## Ligar (cada um numa janela do PowerShell)

Na pasta do v2:

```powershell
npx supabase start
npx supabase functions serve --env-file supabase/functions/.env
```

Na pasta do app antigo:

```powershell
node scripts/servidor-teste-push.mjs
```

Abra http://localhost:5600. O servidor troca **em memória** a URL e a chave do Supabase de produção
pelas do local e o placeholder `VAPID_PUBLIC_KEY` pela chave pública de teste (o `index.html` no disco
não muda; nada vai para produção).

## Stubs no banco local

O banco local só tem `equipe`, `montagem_treinos` e `push_subscriptions`. Para o app antigo abrir sem
faixa de erro e listar os professores no "Novo treino", aplique os stubs (só no LOCAL):

```powershell
Get-Content scripts\stubs-locais.sql | docker exec -i supabase_db_agenda-evolucao-v2 psql -U postgres
```

Cria `config`, `eventos`, `rodizios` (vazias) e deixa a anon key **ler** a `equipe` (em produção a
equipe já é aberta para anon). Desfazer: o mesmo comando com `scripts\stubs-locais-desfazer.sql`.

## Teste automático

```powershell
node scripts/teste-push-local.mjs
```

Aplica os stubs, abre o Google Chrome com um perfil de teste, entra como `profa`, liga os avisos,
entra como `recepteste` (outro navegador) e cadastra um treino para o Professor A pela tela, confere a
resposta da função (200, `enviados ≥ 1`) e a notificação no Chrome de teste, sai (apaga a inscrição)
e desfaz os stubs. Observação: se o seu Chrome também estiver inscrito como Professor A, ele recebe o aviso.
A 1ª vez num perfil novo do Chrome o registro no Google pode levar até ~1 minuto.

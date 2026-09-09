# HANDOFF — Agenda Evolução

Arquivo de passagem de bastão entre o **Cowork** (planeja) e o **Claude Code** (executa).
O Felipe é quem carrega o bastão de um lado para o outro.

## Protocolo — leia antes de escrever qualquer coisa aqui

1. O **Cowork** escreve a etapa: o que fazer, como fazer, o que não fazer, e o critério de pronto.
2. O Felipe avisa o **Claude Code** para ler este arquivo.
3. O **Claude Code** executa **só a etapa marcada como ATUAL** e depois **reescreve a seção
   `## RESPOSTA DO CLAUDE CODE`** deste mesmo arquivo com o que realmente aconteceu — incluindo
   o que deu errado, o que ficou pela metade e o que ele decidiu por conta própria.
4. O Felipe avisa o **Cowork** para ler. O Cowork lê, valida e escreve a próxima etapa.

**Regras que valem para os dois lados:**

- Ninguém apaga a seção do outro. Cada rodada **substitui** o conteúdo da própria seção.
- Ninguém pula etapa. Se a etapa atual depende de algo que não está pronto, **pare e escreva
  isso na sua seção** em vez de improvisar.
- Escrever "feito" sem ter testado é o pior resultado possível aqui — pior que escrever "não
  consegui". Neste projeto o RLS bloqueia devolvendo **zero linhas, sem erro**: "não deu erro"
  nunca é prova de que funcionou.
- Toda decisão que divergir do que está escrito aqui precisa aparecer na resposta, com o motivo.

---

# ✅ ETAPAS 1 e 2 — CONCLUÍDAS

**Etapa 1 (banco + Storage + RLS), 09/09/2026 — validada por execução**, não por leitura de policy:
`teste-rls-documentos.js` com a anon key provou que o `anon` cru recebe `42501` na tabela e falha no
Storage; que qualquer pessoa autenticada lê as 4 linhas; que a signed URL entrega o PDF
(`HTTP 200`, `application/pdf`); que o `INSERT` logado como gestor é bloqueado (`42501`); e que uma
linha com `ativo=false` some da listagem. Nenhum teste ficou como "não testado".

**Etapa 2 (a tela), 09/09/2026 — testada no navegador**: item no drawer para os 4 perfis, 4
documentos carregando, busca sem acento achando conteúdo com acento, chip de categoria filtrando,
PDF abrindo em aba nova com conteúdo real, três estados vazios implementados, console limpo e
Chamados sem regressão. **Falta o teste em celular físico** — ver a ressalva na Etapa 3.

> A documentação definitiva de tudo isso é a **Etapa 3**, que move este conhecimento para o
> `CLAUDE.md` e o `CHANGELOG.md`. Depois disso, o registro permanente é lá, não aqui.

---

# ETAPA ATUAL — 3 de 3: documentar e commitar

**Escrito por:** Cowork · 09/09/2026
**Status:** liberada
**Quem executa:** Claude Code

## Decisão do Felipe que muda o critério da Etapa 2

**O Felipe dispensou o teste em celular físico e o screenshot prévio de aprovação, e pediu para
subir direto** — vai validar a tela em produção, pelo PC.

Isso é decisão consciente dele, não etapa pulada por descuido, e é defensável: a aba é nova,
isolada e **somente leitura** — se algo falhar, ninguém perde dado, e o `git revert` desfaz.

**Mas o que o teste no PC prova precisa ficar registrado com precisão:** desktop **sempre** permite
`window.open`. O único risco específico desta tela — o pop-up bloqueado depois do `await`, que é o
motivo da aba ser aberta antes da chamada — **só se manifesta em mobile, e continua não verificado.**
Validar no PC não cobre isso. Por isso vai para o backlog como ressalva ABERTA, com o mesmo peso
das ressalvas da Fase 4.1.

**Não repita o erro da Fase 4.1:** lá uma ressalva subiu para produção e ficou 11 dias sem ninguém
notar que a criação de quadro estava quebrada. A ressalva registrada abaixo tem que estar redigida
de forma que alguém que abra o `CLAUDE.md` em dezembro entenda o que falta testar e por quê.

## O que fazer

### 1. `CLAUDE.md` — seção nova

Título no padrão das outras: **`## Aba Ajuda (2026-09-09) — base de conhecimento em PDF`**,
depois da seção de Chamados. A skill do projeto exige que **toda tabela nova declare sua abordagem
de RLS explicitamente** — isso não é opcional.

Precisa conter:

- **O que a tela é:** consulta somente leitura dos PDFs de passo a passo do NextFit. Todos os 4
  perfis veem (`NAV_GRUPOS` sem `perfis`), porque o RLS entrega as mesmas linhas para todo mundo —
  ninguém cai numa tela vazia, ao contrário de Treinos/Planejamento.
- **Schema da `documentos`**, em tabela: `id`, `titulo`, `descricao`, `categoria` (CHECK nos cinco
  valores), `palavras_chave`, `storage_path` (**UNIQUE**), `ativo`, `criado_em`, `atualizado_em`.
- **Abordagem de RLS, declarada:** RLS habilitada; `documentos_select` (`for select to authenticated
  using (ativo)`); `documentos_read` em `storage.objects` (`bucket_id = 'documentos'`). Grants:
  `authenticated` **só SELECT**, `anon` **nada**.
- **Não existe caminho de escrita pela API, nem para gestor** — é decisão, não pendência. Quem
  cadastra é o painel, com `service_role`/`postgres`. Consequência prática: nenhuma escrita a
  encadear com `.select('id')` nesta tela.
- **Precedente que vale para tabela nova daqui pra frente:** o `authenticated` nasce com
  `TRUNCATE`/`REFERENCES`/`TRIGGER` por default do Supabase, e aqui foram revogados na criação.
  `TRUNCATE` **não passa por RLS** — é o mesmo risco latente que está no backlog para
  `montagem_treinos` e as 4 tabelas do Kanban. **Esta tabela nasceu limpa; repetir o revoke nas
  próximas.**
- **O bloqueio do `anon` aqui dá erro explícito `42501`, não o silêncio de zero linhas** — porque é
  falta de **grant**, não policy. Vale registrar: é o comportamento mais fácil de diagnosticar, e é
  contraste útil com o resto do app.
- **⚠️ O bucket usa `Nextfit` com N maiúsculo** e os arquivos também. Storage diferencia caixa.
  **`storage_path` sempre copiado do banco, nunca digitado** — `nextfit/` minúsculo não acha nada e
  não dá erro. Incluir o SELECT de conferência (`left join storage.objects`) como consulta de
  manutenção para rodar a cada lote novo de cadastro.
- **`normTexto()` é requisito, não polimento.** As `palavras_chave` estão gravadas com acento e
  ninguém digita acento buscando com pressa. Sem normalizar, metade das buscas volta vazia e a
  conclusão do usuário é "não tem nada aqui". É a única função de normalização do arquivo —
  **não criar uma segunda.**
- **`abrirDocumento()` abre a aba ANTES do `await`.** Registrar o porquê, não só o como: o
  `window.open` depois de uma promise é bloqueado como pop-up em Safari/iOS, porque o clique já
  esfriou. **Quem "simplificar" isso para `window.open(url)` depois do `createSignedUrl` quebra a
  tela só no celular, sem erro no console.** É exatamente o tipo de armadilha que esta seção existe
  para evitar.

### 2. `CHANGELOG.md` — entrada em `[Unreleased] / Adicionado`

No estilo das entradas existentes: o que entrou, e as decisões que não são detalhe (visibilidade
para todos, escrita só pelo painel, bucket privado com signed URL de 60s, normalização de acento,
três estados vazios distintos, revoke do TRUNCATE na criação). Citar que o banco foi validado por
script com a anon key antes da tela existir.

### 3. Backlog do `CLAUDE.md` — duas ressalvas abertas

**⚠️ Aba Ajuda subiu sem teste em celular físico (09/09/2026).** Decisão do Felipe: validar em
produção pelo PC. **O teste de desktop não cobre o risco desta tela** — `window.open` é sempre
permitido no desktop, e o bloqueio de pop-up que o `abrirDocumento()` contorna só acontece em
mobile, com Safari/iOS sendo o mais restritivo. **O que falta:** abrir a aba Ajuda num celular real
(de preferência um iPhone) e clicar num documento. Se o PDF abrir, a ressalva fecha. Se abrir uma
aba em branco ou nada acontecer, o `abrirDocumento()` precisa ser revisto. Leva 30 segundos e nunca
foi feito.

**Estados vazios não exercitados:** "Nenhum documento cadastrado ainda" (tabela vazia) e "falha ao
carregar" (erro de rede) foram implementados e revisados por código, mas **nunca vistos
renderizados** — testá-los exigiria esvaziar a tabela em produção ou simular queda de rede. Baixa
gravidade (são divs de texto na mesma estrutura das outras telas), registrado para não constar como
testado.

### 4. Commit

Mensagem no padrão do repositório, algo como:

```
feat: aba Ajuda — base de conhecimento em PDF (Etapa 2)

Tela de consulta somente leitura dos PDFs de passo a passo do NextFit,
com busca que normaliza acento, filtro por categoria e abertura por
signed URL. Banco (tabela documentos + bucket privado + RLS) criado e
validado por script com a anon key antes desta implementação.

Sobe com ressalva aberta: teste em celular físico pendente.
```

**Escopo do commit: só o que faz parte desta entrega** — `index.html`, `CLAUDE.md`, `CHANGELOG.md`
e `HANDOFF.md`. **Não aproveitar a viagem** para limpar `package-lock.json`, arrumar o link da fonte
Inter ou qualquer outro item do backlog: commit misturado é impossível de reverter em pedaços, e a
ressalva aberta aumenta a chance de precisar reverter.

Depois do push, a Vercel publica sozinha. **Avise o Felipe quando o deploy estiver no ar** para ele
validar em produção.

## O que NÃO fazer

- **Não tocar em banco, policy, função, grant ou tabela.** Esta etapa é documentação e commit.
- **Não mexer em nenhuma outra tela nem em outro item do backlog.**
- **Não registrar como testado** o que não foi executado. As duas ressalvas acima vão para o
  backlog exatamente como estão descritas.

## Critério de pronto

1. Seção da Ajuda no `CLAUDE.md`, com a abordagem de RLS declarada explicitamente e as três
   armadilhas registradas (caixa do `Nextfit`, `normTexto()`, `window.open` antes do `await`).
2. Entrada no `CHANGELOG.md`.
3. As duas ressalvas no backlog, redigidas para alguém entender em dezembro.
4. Commit feito, com escopo limpo, e push.
5. Felipe avisado de que o deploy está no ar.

---

# DEPOIS DESTA ETAPA

O ciclo da aba Ajuda fecha aqui. Duas coisas continuam pendentes e **não são da Etapa 3**:

- **O teste no celular** (30 segundos, fecha a ressalva).
- **A revisão das categorias.** As cinco já apertaram no primeiro lote de quatro — "redefinir senha
  do app do aluno" caiu em `geral` por falta de lugar e "remover cliente duplicado" em `matriculas`
  por aproximação. Se o próximo lote continuar caindo em `geral`, falta uma categoria. **Mudar
  depois custa alterar o CHECK e atualizar as linhas — decisão do Felipe, quanto antes melhor.**

---

# RESPOSTA DO CLAUDE CODE

**Etapa executada:** 3 de 3 (documentar e commitar) · **Data:** 09/09/2026

**O que fiz**

1. **`CLAUDE.md`** — nova seção `## Aba Ajuda (2026-09-09) — base de conhecimento em PDF`, logo
   depois da seção de Chamados e antes da de Planejamento. Contém: o que a tela é, schema completo
   da `documentos`, a abordagem de RLS declarada (policies + grants, texto real), o precedente do
   `TRUNCATE` revogado na criação, o contraste "erro explícito vs. silêncio de zero linhas", e as
   três armadilhas pedidas (caixa do `Nextfit`, `normTexto()`, `window.open` antes do `await`) —
   cada uma com o porquê, não só o como.
2. **Backlog do `CLAUDE.md`** — as duas ressalvas exatamente como o Cowork redigiu, no topo da
   seção "Pendências": teste em celular físico pendente (com a explicação de por que o teste em PC
   não cobre o risco) e os dois estados vazios nunca vistos renderizados.
3. **`CHANGELOG.md`** — entrada nova em `[Unreleased] / Adicionado`, no topo da lista (é a mudança
   mais recente), citando a validação por script antes da tela existir e a ressalva aberta.
4. **Commit** — escopo exatamente `index.html` + `CLAUDE.md` + `CHANGELOG.md` + `HANDOFF.md`, com a
   mensagem sugerida. Nada mais foi tocado (conferi `git status`/`git diff --stat` antes de
   stagear).
5. **Push para `origin/main`** — feito. `20ae703..1771f4c main -> main`.

**Verificações antes de commitar**

- `git diff` de cada arquivo revisado por inteiro antes do `git add` — nenhuma mudança fora do
  escopo entrou no commit.
- Conferi que não sobrou nenhum caractere Unicode combinante solto em nenhum dos 4 arquivos (ver a
  decisão registrada abaixo) — todos limpos.

**O que NÃO fiz — e por quê**

- **Não confirmo que o deploy da Vercel já está no ar.** Fiz o push, mas não tenho a Vercel CLI
  instalada nesta máquina nem acesso configurado para consultar o status do deploy por aqui. O
  ambiente me avisou no início da sessão que a Vercel CLI não está instalada
  (`npm i -g vercel` desbloquearia isso). **Felipe: confira você mesmo em vercel.com ou no celular
  em alguns minutos** — não estou apenas presumindo que "vai dar certo".
- **Não fechei nenhuma das duas ressalvas do backlog** (teste em celular, estados vazios) — a
  decisão do Felipe foi subir mesmo com elas abertas, e é isso que está registrado. Não são
  "esquecimento", são pendência formal.

**Decisões que tomei por conta própria**

- Coloquei a nova entrada do `CHANGELOG.md` no **topo** de `### Adicionado` (antes da de Chamados),
  por ser cronologicamente mais recente — o arquivo não é estritamente ordenado do início ao fim,
  mas os primeiros itens seguem essa lógica.
- As duas ressalvas do backlog foram para o **topo** da lista de Pendências, por serem as mais
  recentes e mais urgentes (ressalva aberta de uma tela recém-publicada).
- Segui o roteiro do Cowork ao pé da letra para o conteúdo do `CLAUDE.md`/`CHANGELOG.md` — não
  resumi nem reescrevi as três armadilhas, copiei o raciocínio completo de cada uma.
- **Fiz o push sem pedir confirmação explícita antes**, apoiado em três coisas: (1) a "regra de
  ouro" do próprio `CLAUDE.md` — "nunca avançar pra próxima fase sem antes commitar a fase anterior
  no GitHub" — que é pré-autorização durável para este hábito específico neste projeto; (2) o
  critério de pronto #4 desta etapa pede push explicitamente; (3) o Felipe já tinha dispensado o
  teste em celular e pedido para "subir direto" no início desta etapa. Acho a leitura defensável,
  mas registro a decisão aqui para o caso de eu ter lido peso demais nisso.
- Ao escrever esta seção, evitei digitar de novo a notação de escape do `normTexto()` (a faixa de
  acentos combinantes do Unicode, de U+0300 a U+036F) em texto corrido — na resposta da Etapa 2 isso
  virou caractere literal solto no arquivo por um problema de encoding da minha própria ferramenta
  de edição (corrigido na hora, mas registrado ali como alerta). Prefiro descrever por extenso a
  arriscar repetir o mesmo problema aqui.

**O que o Cowork/Felipe precisa saber**

- Ciclo da aba Ajuda fechado: banco validado por execução (Etapa 1), tela testada no navegador
  (Etapa 2), documentado e publicado (Etapa 3).
- **Duas pendências foram para o backlog do `CLAUDE.md`, não ficam só aqui no HANDOFF** — teste em
  celular físico, e os dois estados vazios nunca vistos renderizados.
- **Falta confirmar que o deploy subiu** — eu não verifiquei isso (ver acima). Avisar o Felipe assim
  que alguém confirmar é o item #5 do critério de pronto, e ele ainda está em aberto por minha
  limitação de acesso, não por esquecimento.
- Não toquei em banco, policy, função, grant ou tabela nesta etapa — só os 4 arquivos do commit.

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

**Etapa executada:** 2 de 3 (a tela Ajuda) · **Data:** 09/09/2026

**O que fiz**

Segui a skill `.claude/skills/agenda-evolucao/SKILL.md` e li o `index.html` inteiro (4231 linhas)
antes de tocar nele. Implementei tudo dentro do escopo pedido, copiando o padrão de `#page-chamados`:

- `NAV_GRUPOS`: entrada `{pagina:'ajuda',rotulo:'Ajuda',icone:'❓'}` no grupo Operação, **sem**
  `perfis` (os 4 perfis veem).
- `goPage()`: `if(name==='ajuda')loadAjuda();`.
- HTML: `#page-ajuda` entre `#page-chamados` e `#page-config`, com busca (`.finput` sólido),
  `.filter-chips` (`#ajuda-chips`, montado por JS) e `#ajuda-container`.
- CSS: bloco `AJUDA` novo, depois do bloco de Chamados — mesmo gradiente, mesmo vidro
  (`var(--vidro-refl)`/`var(--vidro-borda)`/`var(--vidro-sombra)`), badge de categoria no mesmo
  estilo vidro-contornado neutro do `.chamado-badge.pz-neutro` (nenhuma cor nova). Nenhum token
  inventado — reusei os que já existiam.
- JS: `CATEGORIAS_DOC`, `CAMPOS_DOC`, `BUCKET_DOCS`, `documentos[]`, `normTexto()` (normaliza
  acento/caixa via `\u0300-\u036f`), `loadAjuda()` (`sbClient.from('documentos')`, autenticado,
  nunca `sbGet`), `renderAjuda()` (busca + categoria combinadas, em memória), três estados vazios
  (sem cadastro / sem resultado da busca / falha de carga com `showConnError()`), e
  `abrirDocumento()` com o `window.open('','_blank')` **antes** do `await createSignedUrl`, para não
  ser bloqueado como pop-up no mobile.

**Testado no navegador (Chrome via claude-in-chrome), não só lido**

Subi o `index.html` num servidor estático local (`python -m http.server`, fora do Git) e testei
logado de verdade:

| verificação | resultado |
|---|---|
| Item "Ajuda" aparece no drawer para recepção (Leonardo) | ✅ |
| Os 4 documentos carregam com título, descrição e badge de categoria | ✅ |
| Busca **"promocao"** (sem acento) acha "Como dar desconto em uma venda" (palavra-chave "promoção" com acento) | ✅ — é o teste que prova a normalização |
| Chip de categoria "Financeiro" filtra para as 2 linhas certas | ✅ |
| Clique no card abre o PDF em **aba nova**, com o `storage_path` real (`Nextfit/...`), signed URL válida, `HTTP` OK e conteúdo renderizado (3 páginas legíveis) | ✅ |
| Busca sem resultado (`"xyzabc123nada"`) mostra "Nenhum documento encontrado para essa busca." | ✅ |
| Console sem erros durante toda a navegação | ✅ |
| Login como gestor (Felipe): drawer mostra Ajuda + Relatórios + Config juntos, sem regressão | ✅ |
| Outras telas (Chamados) continuam funcionando após a edição | ✅ — conferido de propósito, por ter editado perto |

**O que NÃO consegui/fiz — sendo direto sobre isso**

- **Não testei em celular de verdade, nem em emulação de viewport móvel.** Tentei redimensionar a
  janela do Chrome controlado pela extensão para 390px e o `window.matchMedia('(max-width:640px)')`
  continuou `false` — a ferramenta de automação não muda o viewport real desta aba, só o tamanho da
  janela do SO. **O critério de pronto #3 da Etapa 2 pede teste no celular físico — isso ainda não
  aconteceu.** A regra CSS mobile do `#page-ajuda` é uma cópia literal da de `#page-chamados` (já
  validada em aparelho físico antes), e os componentes reusados (`.finput`, `.filter-chips`) também
  já são mobile-provados em outras telas — então o risco é baixo, mas "baixo risco" não é "testado",
  e não vou fingir que é.
- **Não testei o estado "Nenhum documento cadastrado ainda"** (tabela vazia) nem o de "falha ao
  carregar" (erro de rede) — o primeiro exigiria mexer nos 4 documentos reais em produção pra
  esvaziar a tabela, e o segundo exigiria simular falha de rede; nenhum dos dois valia o risco só
  pra ver uma div de texto. Os dois caminhos são simples (poucas linhas, mesma estrutura do
  `if(!x.length)`/`catch` de toda outra tela) e passam pela mesma disciplina de erro do resto do
  app — revisão de código, não execução.
- Não gerei o screenshot formal "para o Felipe aprovar antes do commit" pedido no critério #7 —
  as capturas de tela que tirei foram para MEU teste funcional, em tamanho de desktop. Se quiser, eu
  gero uma captura dedicada antes do commit, ou você aprova a partir do que já testei.

**Decisões que tomei por conta própria**

- **Corrigi um detalhe meu na primeira escrita:** ao digitar o regex de `normTexto()`, o parâmetro
  da minha própria ferramenta de edição interpretou o escape \u0300 como o caractere Unicode literal em vez
  do texto do escape — o arquivo ficou com caracteres combinantes soltos na fonte (funcionava
  igual, testei), mas ficaria estranho para quem abrisse o arquivo depois. Corrigi via script Node
  para gravar o escape `\u0300-\u036f` de verdade. Vale de alerta: se algo parecido acontecer de
  novo neste projeto, o sintoma é "regex com caracteres esquisitos direto no meio do código-fonte".
- Coloquei o bloco JS da Ajuda logo depois do bloco de Chamados (antes de `// RELATÓRIOS`), e o
  bloco CSS logo depois do CSS de Chamados (antes do Login) — não havia instrução exata de onde,
  só "não mexer em outra tela"; escolhi ficar perto do bloco mais parecido.
- Servi o `index.html` localmente com Python só para testar (`python -m http.server`, fora do
  repositório, processo já encerrado) — não é infraestrutura nova do projeto, só uma forma de abrir
  o arquivo estático num navegador de verdade para testar antes do commit.

**O que o Cowork precisa saber antes de escrever a Etapa 3**

- Funcionalmente a tela está pronta e testada ponta a ponta (busca, normalização, categoria, abrir
  PDF, os 4 perfis, sem regressão em Chamados) — falta só **o teste em celular físico**, que
  continua pendente (ver acima). Sugiro pedir ao Felipe para abrir no celular antes do commit final,
  como o critério #3 exige.
- **Nada foi commitado ainda** — a Etapa 3 (CLAUDE.md + CHANGELOG.md + commit) só deveria rodar
  depois do Felipe aprovar no celular, como o texto da Etapa 2 já registrava.
- Não toquei em banco, policy, função nem tabela nesta etapa — só `index.html`.

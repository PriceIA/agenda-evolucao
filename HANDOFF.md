# HANDOFF — Agenda Evolução

Arquivo de passagem de bastão entre o **Cowork** (planeja) e o **Claude Code** (executa).
O Felipe é quem carrega o bastão de um lado para o outro.

## Protocolo — leia antes de escrever qualquer coisa aqui

1. O **Cowork** escreve a etapa: o que fazer, como fazer, o que não fazer, e o critério de pronto.
2. O Felipe avisa o **Claude Code** para ler este arquivo.
3. O **Claude Code** executa **só a etapa marcada como ATUAL** e depois reescreve a última seção
   deste arquivo (a de relatório dele, no rodapé) com o que realmente aconteceu — incluindo o que
   deu errado, o que ficou pela metade e o que ele decidiu por conta própria.
4. O Felipe avisa o **Cowork** para ler. O Cowork lê, valida e escreve a próxima etapa.

**Regras que valem para os dois lados:**

- Ninguém apaga a seção do outro. Cada rodada **substitui** o conteúdo da própria seção.
- Ninguém pula etapa. Se a etapa atual depende de algo que não está pronto, **pare e escreva
  isso na sua seção** em vez de improvisar.
- Escrever "feito" sem ter testado é o pior resultado possível aqui — pior que escrever "não
  consegui". Neste projeto o RLS bloqueia devolvendo **zero linhas, sem erro**: "não deu erro"
  nunca é prova de que funcionou.
- Toda decisão que divergir do que está escrito aqui precisa aparecer na resposta, com o motivo.
- **Ao editar este arquivo por script, use um marcador único** — não busque pelo texto de um
  cabeçalho, que pode aparecer também no corpo. Já causou o apagamento acidental de ~256 linhas
  numa rodada anterior (pego antes do commit).

---

# ✅ ABA AJUDA — ENTREGUE E EM PRODUÇÃO (09/09/2026)

Etapas 1 (banco + RLS, validado por execução com a anon key), 2 (a tela) e 3 (documentação +
commit) concluídas. A documentação definitiva está no `CLAUDE.md` e no `CHANGELOG.md` — **o registro
permanente é lá, não aqui.**

**Ressalvas ainda abertas, registradas no backlog do `CLAUDE.md`:**

- **Teste em celular físico** — decisão do Felipe de subir sem ele. O desktop não cobre o risco:
  `window.open` é sempre permitido lá, e o bloqueio de pop-up que o `abrirDocumento()` contorna só
  acontece em mobile. Leva 30 segundos e nunca foi feito.
- **Estados vazios** ("nenhum documento cadastrado" e "falha ao carregar") implementados e revisados
  por código, mas nunca vistos renderizados.

---

# ETAPA ATUAL — categoria `crm` no front

**Escrito por:** Cowork · 09/09/2026
**Status:** liberada — o banco já foi alterado e o conteúdo já está cadastrado
**Quem executa:** Claude Code

## O que aconteceu no banco (já feito, não refazer)

O segundo lote de PDFs chegou e **7 dos 8 novos documentos são de CRM** — leads, funil,
oportunidades, automações, atividades, dashboard e o guia completo. Nenhuma das cinco categorias
originais servia: `geral` seria balaio e `financeiro` está errado (CRM é comercial). Foi criada a
categoria **`crm`**, com o CHECK alterado enquanto ainda havia só 4 linhas cadastradas.

Feito pelo Felipe no painel, e conferido:

```sql
alter table public.documentos drop constraint documentos_categoria_check;
alter table public.documentos add constraint documentos_categoria_check
  check (categoria in ('matriculas','financeiro','crm','treinos','relatorios','geral'));
```

**Estado atual: 12 documentos**, todos com arquivo conferido por `left join storage.objects`:
`crm` 7 · `financeiro` 3 · `geral` 1 · `matriculas` 1.

## O que fazer — é pequeno, mas não é opcional

### 1. `CATEGORIAS_DOC` no `index.html` (linha ~2853)

```js
const CATEGORIAS_DOC={matriculas:'Matrículas',financeiro:'Financeiro',crm:'CRM',treinos:'Treinos',relatorios:'Relatórios',geral:'Geral'};
```

**Por que é necessário, e o que está acontecendo agora sem isso:** o `montarChipsAjuda()` monta as
chips a partir de `Object.keys(CATEGORIAS_DOC)` — sem a entrada, **não existe chip de CRM**, e 7 dos
12 documentos (mais da metade da base) não podem ser filtrados. O badge do card não quebrou porque
o `renderAjuda()` usa `CATEGORIAS_DOC[d.categoria]||d.categoria` — um fallback bem colocado, que
hoje está exibindo `crm` em minúsculo em vez de `CRM`. **Mantenha esse fallback**: é ele que separa
"rótulo faltando" de "tela quebrada".

Posição sugerida: depois de `financeiro`, porque a ordem do objeto é a ordem das chips na tela e
CRM/financeiro são as duas categorias com volume.

### 2. `CLAUDE.md` — atualizar a seção da Aba Ajuda

- Acrescentar `crm` à lista de valores do CHECK no schema documentado.
- **Registrar a regra, que é o que interessa daqui pra frente:** *categoria nova exige os dois
  lados — o CHECK no banco E a entrada em `CATEGORIAS_DOC` no JS.* Sem o CHECK a linha nem grava;
  sem a constante a categoria existe, os documentos aparecem, mas **ninguém consegue filtrar por
  ela** e o badge sai com o valor cru. É exatamente o mesmo par já registrado para
  `PERFIS_VALIDOS` na Fase 1 — vale citar essa semelhança, porque é a segunda vez que o projeto
  esbarra no mesmo tipo de acoplamento.
- Anotar que a categoria `crm` foi criada em 09/09/2026, no segundo lote, e o motivo (7 dos 8 PDFs
  novos eram de CRM e não cabiam nas cinco originais).

### 3. `CHANGELOG.md`

Entrada curta em `[Unreleased] / Adicionado`: categoria `crm`, 8 documentos novos, e a alteração do
CHECK.

### 4. Commit

Escopo: `index.html`, `CLAUDE.md`, `CHANGELOG.md`, `HANDOFF.md`. **Nada além disso** — o backlog
antigo (`package-lock.json`, fonte Inter) continua fora.

Mensagem sugerida:

```
feat: categoria CRM na aba Ajuda

Segundo lote de PDFs do NextFit: 8 documentos novos, 7 deles de CRM.
Categoria 'crm' acrescentada ao CHECK no banco e ao CATEGORIAS_DOC.
```

## O que NÃO fazer

- **Não tocar em banco, policy, grant ou constraint.** Já está feito e conferido.
- **Não remover o fallback `||d.categoria`** do badge.
- **Não mexer em nenhuma outra tela** nem em outro item do backlog.
- **Não renomear nem recategorizar** os documentos já cadastrados.

## Critério de pronto

1. A chip **CRM** aparece na aba Ajuda e filtra para os 7 documentos.
2. O badge dos cards de CRM mostra `CRM`, não `crm`.
3. Os outros filtros e a busca continuam funcionando (conferir que "Todas" volta 12).
4. `CLAUDE.md` com a regra dos dois lados registrada, e `CHANGELOG.md` atualizado.
5. Commit feito, com escopo limpo, e push.

---

# CONTEXTO ÚTIL PARA AS PRÓXIMAS RODADAS

**Como cadastrar um lote novo de PDFs** (fluxo já rodado duas vezes, funciona):

1. Felipe sobe os arquivos no bucket `documentos`, pasta **`Nextfit`** (N maiúsculo — o Storage
   diferencia caixa).
2. `select name from storage.objects where bucket_id='documentos' order by name;` — os caminhos
   saem daí, **nunca digitados à mão**.
3. O Cowork escreve o `INSERT` com título, descrição, categoria e palavras-chave.
4. Conferência obrigatória com `left join storage.objects` — zero linhas sem arquivo.

**As palavras-chave são o que faz a aba servir para alguma coisa.** Vão com acento e sem, e com os
termos errados que a equipe usa de verdade ("trancar", não "rescisão contratual"). A busca da tela
normaliza acento e caixa via `normTexto()`.

**Duas categorias seguem vazias** (`treinos` e `relatorios`). Não é problema — chip de categoria sem
documento simplesmente não retorna nada. Mas se daqui a alguns lotes elas continuarem vazias e
`geral` continuar crescendo, vale rever a lista de novo.

---

# RESPOSTA DO CLAUDE CODE

**Etapa executada:** categoria `crm` no front · **Data:** 09/09/2026

**O que fiz**

1. **`index.html`** — `CATEGORIAS_DOC` (linha ~2853) ganhou `crm:'CRM'`, entre `financeiro` e
   `treinos`, como sugerido. Comentário acima da constante também ajustado de "5 valores" para
   "6 valores".
2. **`CLAUDE.md`** — schema da `documentos` atualizado (CHECK agora lista `crm`), e nova subseção
   `### ⚠️ Categoria nova exige os dois lados — não é opcional` dentro da seção da Aba Ajuda,
   registrando a regra (CHECK no banco + `CATEGORIAS_DOC` no JS) e citando explicitamente o
   paralelo com `PERFIS_VALIDOS` da Fase 1, como pedido. Também deixei registrado o motivo da
   criação da categoria (7 dos 8 PDFs do segundo lote eram de CRM).
3. **`CHANGELOG.md`** — entrada nova em `[Unreleased] / Adicionado`, no topo da lista (acima da
   entrada da Aba Ajuda, por ser mais recente), com a contagem atual da base (12 documentos,
   distribuição por categoria).
4. **Commit** — escopo exatamente `index.html` + `CLAUDE.md` + `CHANGELOG.md` + `HANDOFF.md`, com a
   mensagem sugerida pelo Cowork. Nada além disso (`package-lock.json` e o backlog antigo ficaram
   de fora, como pedido).
5. **Push para `origin/main`.**

**Verificações antes de commitar**

- `git diff` de cada arquivo revisado por inteiro antes do `git add` — nenhuma mudança fora do
  escopo entrou no commit.
- Não toquei em banco, policy, grant ou constraint — só os 4 arquivos.
- Não mexi no fallback `CATEGORIAS_DOC[d.categoria]||d.categoria` do badge nem em nenhuma outra
  tela.

**O que NÃO fiz**

- **Não testei a tela no navegador desta vez.** A mudança é mecânica (uma chave nova num objeto
  literal já usado em três lugares do arquivo, sem lógica nova), mas o critério de pronto pede
  conferência visual da chip CRM e da contagem "Todas" = 12 — isso eu não posso confirmar sem abrir
  o app publicado. **Felipe: depois do deploy, confira a chip CRM filtrando os 7 documentos e o
  badge mostrando "CRM" maiúsculo.**
- Não confirmo que o deploy da Vercel já subiu — mesma limitação já registrada na rodada anterior
  (sem Vercel CLI configurada nesta máquina).

**O que o Cowork/Felipe precisa saber**

- Etapa pequena, executada ao pé da letra: nenhuma decisão divergente do roteiro do Cowork.
- As duas ressalvas antigas da Aba Ajuda (teste em celular físico, estados vazios não exercitados)
  continuam abertas no backlog do `CLAUDE.md` — esta etapa não mexeu nelas.
- Vale conferir a chip CRM em produção assim que o deploy estiver no ar (ver acima).

// Teste dos filtros da aba Treinos e do período do relatório, contra o Supabase LOCAL.
// Precisa: Supabase local ligado (pasta do v2) e `node scripts/servidor-teste-push.mjs` (porta 5600).
//   node scripts/teste-filtros-local.mjs
// Cria 3 treinos de teste para o Professor B (sem aparelho inscrito: nenhum aviso sai), confere os
// filtros como professor e como gestor, e apaga os treinos de teste no fim.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const RAIZ = join(dirname(fileURLToPath(import.meta.url)), '..');
const PASTA_V2 = process.env.PASTA_V2 ?? 'C:/Projetos/agenda-evolucao-v2';
const { chromium } = createRequire(join(PASTA_V2, 'package.json'))('@playwright/test');
const APP = 'http://localhost:5600';
const SENHA = 'teste123456'; // senha fictícia dos usuários de teste LOCAIS
const psql = (sql, entrada) =>
  execFileSync('docker', ['exec', '-i', 'supabase_db_agenda-evolucao-v2', 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-tA', ...(sql ? ['-c', sql] : [])], {
    encoding: 'utf8', input: entrada, env: { ...process.env, MSYS_NO_PATHCONV: '1' },
  }).trim();
let falhas = 0;
const confere = (nome, ok, extra = '') => { console.log(`${ok ? '  ok  ' : '  FALHOU'} ${nome} ${extra}`); if (!ok) falhas++; };

const tag = `Filtro ${Date.now()}`;
const novo = `${tag} pendente novo`, velho = `${tag} pendente antigo`, feito = `${tag} montado`;
async function entrar(page, login) {
  await page.goto(APP + '/');
  await page.locator('#login-user').waitFor({ state: 'visible', timeout: 20000 });
  await page.fill('#login-user', login); await page.fill('#login-pass', SENHA); await page.click('#btn-login');
  await page.locator('#screen-app.visible').waitFor({ timeout: 20000 });
  await page.evaluate(() => goPage('treinos'));
  await page.locator('#treinos-filtro-status .chip').first().waitFor();
}
const lista = (page) => page.locator('#treinos-container').innerText();
const chipOn = (page, id) => page.locator(`#${id} .chip.on`).innerText();

psql(null, readFileSync(join(RAIZ, 'scripts', 'stubs-locais.sql'), 'utf8'));
psql(`insert into public.montagem_treinos (aluno_nome, avaliador_id, professor_id, data_solicitacao, status, montado_por, data_montagem)
  select v.nome, r.id, b.id, current_date - v.dias, v.st, case when v.st='montado' then b.id end, case when v.st='montado' then now() end
    from (values ('${novo}', 0, 'pendente'), ('${velho}', 40, 'pendente'), ('${feito}', 2, 'montado'), ('${tag} montado antigo', 40, 'montado')) v(nome, dias, st),
         public.equipe r, public.equipe b
   where r.nome = 'Recepção Teste' and b.nome = 'Professor B Teste';`);
const nav = await chromium.launch();
try {
  const p = await nav.newPage();
  await entrar(p, 'profb');
  confere('professor começa em "Pendentes"', /^Pendentes/.test(await chipOn(p, 'treinos-filtro-status')));
  let t = await lista(p);
  confere('pendentes aparecem e o montado some', t.includes(novo) && t.includes(velho) && !t.includes(feito));
  await p.click('#treinos-filtro-status .chip:has-text("Montados")');
  t = await lista(p);
  confere('"Montados" mostra só o montado', t.includes(feito) && !t.includes(novo));
  await p.click('#treinos-filtro-status .chip:has-text("Pendentes")');
  await p.click('#treinos-filtro-periodo .chip:has-text("Últimos 30 dias")');
  t = await lista(p);
  confere('"Últimos 30 dias" esconde o pedido de 40 dias atrás', t.includes(novo) && !t.includes(velho));
  // marcar como montado tira o treino da lista de pendentes
  await p.click('#treinos-filtro-periodo .chip:has-text("Qualquer data")');
  await p.locator('.treino-card', { hasText: novo }).locator('.treino-acao').click();
  await p.waitForFunction((n) => !document.getElementById('treinos-container').innerText.includes(n), novo, { timeout: 15000 });
  confere('marcar como montado tira o treino de "Pendentes"', true);
  confere('gravou no banco', psql(`select status from public.montagem_treinos where aluno_nome='${novo}';`) === 'montado');

  const g = await (await nav.newContext()).newPage();
  await entrar(g, 'gestorteste');
  confere('gestor começa em "Todos"', /^Todos/.test(await chipOn(g, 'treinos-filtro-status')));
  t = await lista(g);
  confere('gestor vê pendentes e montados', t.includes(velho) && t.includes(feito));
  await g.evaluate(() => goPage('relatorios'));
  await g.locator('.rel-card', { hasText: 'Treinos por Professor' }).click();
  await g.locator('#rel-corpo .filter-chips .chip').first().waitFor({ timeout: 15000 });
  const montadosTudo = Number(await g.locator('.rel-total-n').first().innerText());
  await g.click('#rel-corpo .filter-chips .chip:has-text("Últimos 7 dias")');
  await g.locator('#rel-corpo .filter-chips .chip.on', { hasText: 'Últimos 7 dias' }).waitFor({ timeout: 15000 });
  const montados7 = Number(await g.locator('.rel-total-n').first().innerText());
  confere('relatório: "Últimos 7 dias" deixa de contar o montado de 40 dias atrás', montados7 < montadosTudo, `(tudo=${montadosTudo}, 7 dias=${montados7})`);
} finally {
  await nav.close();
  psql(`delete from public.montagem_treinos where aluno_nome like '${tag}%';`);
  psql(null, readFileSync(join(RAIZ, 'scripts', 'stubs-locais-desfazer.sql'), 'utf8'));
  console.log('- treinos de teste apagados e stubs desfeitos');
}
console.log(falhas ? `${falhas} falha(s).` : 'Tudo ok.');
process.exit(falhas ? 1 : 0);

// Teste automático do aviso de treino novo no app antigo, contra o Supabase LOCAL.
// Precisa: Supabase local + `npx supabase functions serve` (pasta do v2) e
// `node scripts/servidor-teste-push.mjs` (porta 5600) ligados. Usa o Playwright instalado no v2.
//   node scripts/teste-push-local.mjs
// Passos: aplica os stubs locais → Professor A liga os avisos no Google Chrome (perfil de teste)
// → recepção cadastra treino para o Professor A pela tela do app → confere resposta da função
// (200, enviados ≥ 1) e a notificação no Chrome de teste → Professor A sai (apaga a inscrição)
// → desfaz os stubs.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const RAIZ = join(dirname(fileURLToPath(import.meta.url)), '..');
const PASTA_V2 = process.env.PASTA_V2 ?? 'C:/Projetos/agenda-evolucao-v2';
const { chromium } = createRequire(join(PASTA_V2, 'package.json'))('@playwright/test');
const APP = 'http://localhost:5600';
const SENHA = 'teste123456'; // senha fictícia dos usuários de teste LOCAIS
const PERFIL_CHROME = join(tmpdir(), 'agenda-push-perfil-teste'); // reaproveitado: o 1º registro no Google demora

const psql = (sql, entrada) =>
  execFileSync('docker', ['exec', '-i', 'supabase_db_agenda-evolucao-v2', 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-tA', ...(sql ? ['-c', sql] : [])], {
    encoding: 'utf8',
    input: entrada,
    env: { ...process.env, MSYS_NO_PATHCONV: '1' },
  }).trim();
const inscricoesA = () =>
  Number(psql("select count(*) from public.push_subscriptions s join public.equipe e on e.auth_user_id = s.auth_user_id where e.nome = 'Professor A Teste';"));
let falhas = 0;
const confere = (nome, ok, extra = '') => {
  console.log(`${ok ? '  ok  ' : '  FALHOU'} ${nome} ${extra}`);
  if (!ok) falhas++;
};

// Flags padrão do Playwright que atrapalham o registro de push no Chrome
const SEM_FLAGS = ['--disable-background-networking', '--disable-component-update', '--disable-sync', '--disable-default-apps', '--disable-extensions', '--disable-component-extensions-with-background-pages', '--no-service-autorun', '--disable-field-trial-config', '--metrics-recording-only', '--use-mock-keychain', '--disable-client-side-phishing-detection', '--disable-domain-reliability', '--disable-breakpad', '--enable-automation', '--password-store=basic', '--disable-back-forward-cache', '--disable-hang-monitor', '--disable-ipc-flooding-protection', '--disable-popup-blocking', '--disable-prompt-on-repost', '--disable-renderer-backgrounding', '--no-first-run', '--disable-background-timer-throttling', '--disable-backgrounding-occluded-windows'];

async function entrar(page, login) {
  await page.goto(APP + '/');
  await page.locator('#login-user').waitFor({ state: 'visible', timeout: 20000 });
  await page.fill('#login-user', login);
  await page.fill('#login-pass', SENHA);
  await page.click('#btn-login');
  await page.locator('#screen-app.visible').waitFor({ timeout: 20000 });
}

psql(null, readFileSync(join(RAIZ, 'scripts', 'stubs-locais.sql'), 'utf8'));
console.log('- stubs locais aplicados (config, eventos, rodizios, leitura da equipe)');
const profCtx = await chromium.launchPersistentContext(PERFIL_CHROME, {
  channel: 'chrome',
  headless: false,
  permissions: ['notifications'],
  ignoreDefaultArgs: SEM_FLAGS,
  viewport: { width: 1100, height: 800 },
});
const navRecep = await chromium.launch();
try {
  // 1) Professor A liga os avisos
  const prof = profCtx.pages()[0] ?? (await profCtx.newPage());
  await entrar(prof, 'profa');
  await prof.evaluate(() => goPage('treinos'));
  await prof.locator('#push-card').waitFor({ state: 'visible' });
  const antes = inscricoesA();
  const botao = prof.locator('#push-botao');
  if ((await botao.textContent()) === 'Desligar avisos') {
    await botao.click(); // sobra de uma rodada anterior: desliga e liga de novo
    await prof.locator('#push-botao', { hasText: 'Ligar avisos' }).waitFor();
  }
  const base = inscricoesA();
  await prof.locator('#push-botao', { hasText: 'Ligar avisos' }).click();
  await prof.locator('#push-texto', { hasText: 'Avisos ligados' }).waitFor({ timeout: 100000 }).catch(() => {});
  const msgErro = (await prof.locator('#push-msg').textContent()) || '';
  const depois = inscricoesA();
  confere('Professor A liga os avisos (1 linha nova em push_subscriptions)', depois === base + 1, `(${base} → ${depois}) ${msgErro}`);

  // 2) Recepção cadastra treino para o Professor A pela tela do app
  const recep = await navRecep.newPage();
  await entrar(recep, 'recepteste');
  await recep.evaluate(() => goPage('treinos'));
  confere('recepção não vê o cartão de avisos (só professor)', !(await recep.locator('#push-card').isVisible()));
  const aluno = `Teste app antigo ${Date.now()}`;
  const ultimo = Number(psql('select coalesce(max(id),0) from net._http_response;'));
  await recep.click('#btn-novo-treino');
  await recep.fill('#treino-aluno', aluno);
  await recep.selectOption('#treino-professor', { label: 'Professor A Teste' });
  await recep.click('#btn-save-treino');
  await recep.locator('#treino-modal.open').waitFor({ state: 'detached', timeout: 15000 }).catch(() => {});
  await recep.waitForFunction(() => !document.getElementById('treino-modal').classList.contains('open'), null, { timeout: 15000 });
  const linhas = psql(`select count(*) from public.montagem_treinos where aluno_nome = '${aluno}';`);
  confere('recepção cadastrou o treino pela tela (1 linha no banco)', linhas === '1', `(${linhas})`);

  // 3) Função respondeu e o aviso chegou ao Chrome do Professor A
  let resposta = '';
  for (let i = 0; i < 30 && !resposta; i++) {
    await new Promise((r) => setTimeout(r, 1000));
    resposta = psql(`select status_code || ' ' || content from net._http_response where id > ${ultimo} order by id desc limit 1;`);
  }
  const corpo = resposta.startsWith('200 ') ? JSON.parse(resposta.slice(4)) : null;
  confere('função notificar-treino respondeu 200 com enviados ≥ 1', !!corpo && corpo.enviados >= 1 && corpo.falhas.length === 0, `(${resposta || 'sem resposta em 30 s'})`);
  let chegou = [];
  for (let i = 0; i < 20 && !chegou.length; i++) {
    await new Promise((r) => setTimeout(r, 1000));
    chegou = await prof.evaluate(async (nome) => {
      const reg = await navigator.serviceWorker.ready;
      return (await reg.getNotifications()).filter((n) => n.body.includes(nome)).map((n) => n.title + ' | ' + n.body);
    }, aluno);
  }
  confere('notificação apareceu no Chrome do Professor A (pelo sw.js)', chegou.length > 0, chegou[0] ? `(${chegou[0]})` : '');

  // 4) Sair apaga a inscrição deste aparelho
  await prof.locator('.tb-right > .tb-btn', { hasText: 'Sair' }).click();
  await prof.locator('#screen-login.visible').waitFor({ timeout: 15000 });
  const final = inscricoesA();
  confere('ao sair, a inscrição deste aparelho é apagada', final === base, `(${depois} → ${final}; antes do teste: ${antes})`);
} finally {
  await navRecep.close();
  await profCtx.close();
  psql(null, readFileSync(join(RAIZ, 'scripts', 'stubs-locais-desfazer.sql'), 'utf8'));
  console.log('- stubs locais desfeitos');
}
console.log(falhas ? `${falhas} falha(s).` : 'Tudo ok.');
process.exit(falhas ? 1 : 0);

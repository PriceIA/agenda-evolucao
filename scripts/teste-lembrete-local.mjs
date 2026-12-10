// Teste do LEMBRETE de 3 em 3 dias (docs/push/04_lembrete_3_em_3_dias.sql aplicado no banco LOCAL).
// Professor A liga os avisos no Chrome de teste; um treino pendente "cadastrado" em 12/12 recebe o
// lembrete quando a rotina roda simulando 15/12 (3 dias). Confere o texto da notificação.
// Base: o teste do aviso de treino novo, abaixo.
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
const profCtx = await chromium.launchPersistentContext(PERFIL_CHROME, {
  channel: 'chrome', headless: false, permissions: ['notifications'], ignoreDefaultArgs: SEM_FLAGS,
  viewport: { width: 1100, height: 800 },
});
const aluno = `Teste lembrete ${Date.now()}`;
try {
  const prof = profCtx.pages()[0] ?? (await profCtx.newPage());
  await entrar(prof, 'profa');
  await prof.evaluate(() => goPage('treinos'));
  await prof.locator('#push-card').waitFor({ state: 'visible' });
  if ((await prof.locator('#push-botao').textContent()) !== 'Desligar avisos') {
    await prof.locator('#push-botao', { hasText: 'Ligar avisos' }).click();
    await prof.locator('#push-texto', { hasText: 'Avisos ligados' }).waitFor({ timeout: 100000 });
  }
  confere('Professor A com avisos ligados', true);
  psql(`insert into public.montagem_treinos (aluno_nome, avaliador_id, professor_id, created_at)
    select '${aluno}', r.id, a.id, '2026-12-12 10:00-03' from public.equipe r, public.equipe a
     where r.nome = 'Recepção Teste' and a.nome = 'Professor A Teste';`);
  await new Promise((r) => setTimeout(r, 4000)); // deixa o aviso de "treino novo" passar
  const ultimo = Number(psql('select coalesce(max(id),0) from net._http_response;'));
  const pedidos = psql("select public.enviar_lembretes_treino('2026-12-15');");
  confere('rotina simulando 15/12 pediu lembrete(s)', Number(pedidos) >= 1, `(${pedidos})`);
  let resposta = '';
  for (let i = 0; i < 30 && !/enviados":[1-9]/.test(resposta); i++) {
    await new Promise((r) => setTimeout(r, 1000));
    resposta = psql(`select string_agg(status_code || ' ' || content, ' | ') from net._http_response where id > ${ultimo};`);
  }
  confere('função respondeu 200 com enviados ≥ 1', /200 \{"enviados":[1-9]/.test(resposta), `(${resposta})`);
  let chegou = [];
  for (let i = 0; i < 20 && !chegou.length; i++) {
    await new Promise((r) => setTimeout(r, 1000));
    chegou = await prof.evaluate(async (nome) => {
      const reg = await navigator.serviceWorker.ready;
      return (await reg.getNotifications()).filter((n) => n.body.includes(nome)).map((n) => n.title + ' | ' + n.body);
    }, aluno);
  }
  await new Promise((r) => setTimeout(r, 3000));
  chegou = await prof.evaluate(async (nome) => (await (await navigator.serviceWorker.ready).getNotifications()).filter((n) => n.body.includes(nome)).map((n) => n.title + ' | ' + n.body), aluno);
  confere('notificação de LEMBRETE apareceu ("pendente há 3 dias")', chegou.some((c) => c.startsWith('Lembrete') && c.includes('pendente há 3 dias')), `(${chegou.join(' ; ')})`);
  await prof.locator('.tb-right > .tb-btn', { hasText: 'Sair' }).click();
  await prof.locator('#screen-login.visible').waitFor({ timeout: 15000 });
} finally {
  await profCtx.close();
  psql(`delete from public.montagem_treinos where aluno_nome = '${aluno}';`);
  psql(null, readFileSync(join(RAIZ, 'scripts', 'stubs-locais-desfazer.sql'), 'utf8'));
  console.log('- treino de teste apagado e stubs desfeitos');
}
console.log(falhas ? `${falhas} falha(s).` : 'Tudo ok.');
process.exit(falhas ? 1 : 0);

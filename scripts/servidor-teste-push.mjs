// Servidor de TESTE do aviso de treino novo, contra o Supabase LOCAL (Docker do app v2).
// Só módulos do Node. NÃO altera o index.html no disco: troca EM MEMÓRIA, a cada pedido,
//   - a URL do Supabase de produção  -> /sb (repassado para http://127.0.0.1:54321)
//   - a anon key de produção          -> chave pública do Supabase local
//   - VAPID_PUBLIC_KEY (placeholder)  -> chave pública de push do v2
// Assim nenhum clique neste servidor chega à produção.
// Uso (Supabase local + `npx supabase functions serve` ligados na pasta do v2):
//   node scripts/servidor-teste-push.mjs        -> http://localhost:5600
// Variáveis opcionais: PORTA (5600), PASTA_V2 (C:/Projetos/agenda-evolucao-v2)
import http from 'node:http';
import { readFileSync, existsSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { extname, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const RAIZ = join(dirname(fileURLToPath(import.meta.url)), '..');
const PORTA = Number(process.env.PORTA ?? 5600);
const PASTA_V2 = process.env.PASTA_V2 ?? 'C:/Projetos/agenda-evolucao-v2';
const SUPABASE = 'http://127.0.0.1:54321';

const bruto = execSync('npx supabase status -o json', {
  cwd: PASTA_V2,
  encoding: 'utf8',
  stdio: ['ignore', 'pipe', 'ignore'],
});
const status = JSON.parse(bruto.slice(bruto.indexOf('{'), bruto.lastIndexOf('}') + 1));
if (!/^http:\/\/(127\.0\.0\.1|localhost):54321/.test(status.API_URL)) {
  console.error('O Supabase do status não é o LOCAL. Parei.');
  process.exit(1);
}
const anonLocal = status.ANON_KEY ?? status.PUBLISHABLE_KEY;

// Chave PÚBLICA de push, derivada da chave guardada em supabase/functions/.env do v2 (a privada nunca sai daqui).
// Opcional: sem o .env (ex.: só para testar o ponto) o app abre normal e só o cartão de avisos fica "não configurado".
let vapidPublica = null;
try {
  const linha = readFileSync(join(PASTA_V2, 'supabase', 'functions', '.env'), 'utf8')
    .split(/\r?\n/)
    .find((l) => l.startsWith('VAPID_KEYS_JSON='));
  const jwk = JSON.parse(linha.slice('VAPID_KEYS_JSON='.length)).publicKey;
  vapidPublica = Buffer.concat([
    Buffer.from([4]),
    Buffer.from(jwk.x, 'base64url'),
    Buffer.from(jwk.y, 'base64url'),
  ]).toString('base64url');
} catch {
  console.log('(sem chave de push local: avisos de treino ficam desligados neste teste)');
}

function indexLocal() {
  let s = readFileSync(join(RAIZ, 'index.html'), 'utf8');
  const trocas = [
    [/const SB_URL='https:\/\/[a-z0-9]+\.supabase\.co';/, "const SB_URL=location.origin+'/sb';"],
    [/const SB_KEY='[^']+';/, `const SB_KEY='${anonLocal}';`],
    ...(vapidPublica ? [[/const VAPID_PUBLIC_KEY='[^']*';/, `const VAPID_PUBLIC_KEY='${vapidPublica}';`]] : []),
  ];
  for (const [de, para] of trocas) {
    if (!de.test(s)) throw new Error('Não achei no index.html: ' + de);
    s = s.replace(de, para);
  }
  if (s.includes('.supabase.co')) throw new Error('Sobrou endereço de produção no index.html servido.');
  return s;
}

const tipos = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.webmanifest': 'application/manifest+json',
  '.png': 'image/png',
};

http
  .createServer(async (req, res) => {
    const url = new URL(req.url, 'http://x');
    if (url.pathname.startsWith('/sb/')) {
      const corpo = ['GET', 'HEAD'].includes(req.method) ? undefined : Buffer.concat(await req.toArray());
      const cab = { ...req.headers };
      for (const k of ['host', 'content-length', 'accept-encoding', 'origin', 'referer', 'cf-connecting-ip', 'x-forwarded-for']) delete cab[k];
      // Ponto eletrônico: em produção a Cloudflare do Supabase escreve o IP real em cf-connecting-ip.
      // Aqui quem faz esse papel é este servidor (o que o aparelho mandar nesse cabeçalho é descartado acima).
      cab['cf-connecting-ip'] = (req.socket.remoteAddress || '').replace(/^::ffff:/, '');
      try {
        const r = await fetch(SUPABASE + url.pathname.slice(3) + url.search, { method: req.method, headers: cab, body: corpo });
        const saida = Object.fromEntries(
          [...r.headers].filter(([k]) => !['content-encoding', 'content-length', 'transfer-encoding', 'connection'].includes(k)),
        );
        res.writeHead(r.status, saida);
        return res.end(Buffer.from(await r.arrayBuffer()));
      } catch (e) {
        res.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
        return res.end('Supabase local não respondeu: ' + e.message);
      }
    }
    try {
      const arquivo = url.pathname === '/' ? 'index.html' : url.pathname.slice(1);
      const caminho = join(RAIZ, arquivo);
      // qualquer caminho desconhecido (ex.: /treinos) devolve o app, como um app de página única
      const ehArquivo = /^[\w.-]+$/.test(arquivo) && existsSync(caminho) && arquivo !== 'index.html';
      const corpo = ehArquivo ? readFileSync(caminho) : indexLocal();
      res.writeHead(200, {
        'Content-Type': ehArquivo ? (tipos[extname(caminho)] ?? 'application/octet-stream') : tipos['.html'],
        'Cache-Control': 'no-store',
      });
      res.end(corpo);
    } catch (e) {
      res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(e.message);
    }
  })
  .listen(PORTA, async () => {
    console.log(`App antigo (TESTE, Supabase local) em http://localhost:${PORTA}`);
    // endereços para abrir no CELULAR conectado ao mesmo Wi-Fi deste PC
    const { networkInterfaces } = await import('node:os');
    for (const lista of Object.values(networkInterfaces()))
      for (const n of lista || []) if (n.family === 'IPv4' && !n.internal) console.log(`  no celular (mesmo Wi-Fi): http://${n.address}:${PORTA}`);
  });

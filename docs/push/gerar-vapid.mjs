// Gera o par de chaves VAPID (uma vez só; guarde e reutilize — trocar invalida todas as inscrições).
// Uso:  node scripts/gerar-vapid.mjs
// Saída:
//   1) a linha VAPID_KEYS_JSON=... para colar em supabase/functions/.env  (SEGREDO)
//   2) a chave PÚBLICA: no app antigo vai na constante VAPID_PUBLIC_KEY do index.html
const { subtle } = globalThis.crypto;
const keys = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, [
  'sign',
  'verify',
]);
const jwk = {
  publicKey: await subtle.exportKey('jwk', keys.publicKey),
  privateKey: await subtle.exportKey('jwk', keys.privateKey),
};
const raw = new Uint8Array(await subtle.exportKey('raw', keys.publicKey));
const b64url = Buffer.from(raw).toString('base64url');
console.log('# ---- supabase/functions/.env (SEGREDO: não commitar) ----');
console.log(`VAPID_KEYS_JSON=${JSON.stringify(jwk)}`);
console.log('\n# ---- .env.local do app (chave pública, pode ir para o front) ----');
console.log(`VITE_VAPID_PUBLIC_KEY=${b64url}`);

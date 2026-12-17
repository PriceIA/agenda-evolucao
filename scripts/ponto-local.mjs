// Prepara o ponto eletrônico no Supabase LOCAL (Docker do app v2) para testar com os sócios.
// NUNCA aponta para a produção: recusa se a API não for 127.0.0.1/localhost.
//
// Uso (com `npx supabase start` ligado na pasta do v2):
//   node scripts/ponto-local.mjs             -> cria tudo (pode rodar de novo, não duplica)
//   node scripts/ponto-local.mjs --desfazer  -> apaga fotos, tabelas e funções do ponto do banco LOCAL
// Variável opcional: PASTA_V2 (padrão C:/Projetos/agenda-evolucao-v2)
//
// O que "cria tudo" faz, nesta ordem:
//   1. stubs do app antigo (scripts/stubs-locais.sql) + docs/ponto/01_ponto.sql no banco local
//   2. logins de teste (senha teste123456): socio1 e socio2 (gestor), gestorteste, recepteste, profa, profb
//   3. Wi-Fi de teste = as faixas de rede de casa (192.168.x, 10.x, 172.16-31.x, localhost)
//   4. escalas + salários de exemplo para profa, profb e recepteste
//   5. duas semanas de batidas de EXEMPLO (para o relatório não abrir vazio) com uma selfie genérica
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const RAIZ = join(dirname(fileURLToPath(import.meta.url)), '..');
const PASTA_V2 = process.env.PASTA_V2 ?? 'C:/Projetos/agenda-evolucao-v2';
const DESFAZER = process.argv.includes('--desfazer');
const SENHA = 'teste123456';

let bruto;
try {
  bruto = execSync('npx supabase status -o json', { cwd: PASTA_V2, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
} catch {
  console.error('Não consegui ler o Supabase local. Ligue antes, na pasta do v2:  npx supabase start');
  process.exit(1);
}
const status = JSON.parse(bruto.slice(bruto.indexOf('{'), bruto.lastIndexOf('}') + 1));
const API = status.API_URL ?? 'http://127.0.0.1:54321';
if (!/^http:\/\/(127\.0\.0\.1|localhost):/.test(API)) { console.error('Recusado: o Supabase não é o LOCAL (' + API + ').'); process.exit(1); }
const SERVICE = Object.entries(status).find(([k]) => /^(SERVICE_ROLE_KEY|SECRET_KEY)$/.test(k))?.[1];
if (!SERVICE) { console.error('Não achei a chave secreta local no status.'); process.exit(1); }
const h = { apikey: SERVICE, ...(SERVICE.startsWith('eyJ') ? { Authorization: 'Bearer ' + SERVICE } : {}) };

// O container do banco se chama supabase_db_<project_id>; acha pelo nome em vez de chutar.
const CONT = execSync('docker ps --format "{{.Names}}"', { encoding: 'utf8' }).split(/\r?\n/).find((n) => n.startsWith('supabase_db_'));
if (!CONT) { console.error('Não achei o container supabase_db_* no Docker.'); process.exit(1); }
const sql = (texto, nome) => {
  try { execSync(`docker exec -i ${CONT} psql -q -v ON_ERROR_STOP=1 -U postgres`, { input: texto, stdio: ['pipe', 'ignore', 'pipe'] }); }
  catch (e) { console.error('Falhou: ' + nome + '\n' + String(e.stderr || e.message)); process.exit(1); }
  console.log('ok  ' + nome);
};
const ler = (p) => readFileSync(join(RAIZ, p), 'utf8');

async function apagarFotos() {
  const listar = async (prefixo) => {
    const r = await fetch(`${API}/storage/v1/object/list/ponto-fotos`, { method: 'POST', headers: { ...h, 'Content-Type': 'application/json' }, body: JSON.stringify({ prefix: prefixo, limit: 1000 }) });
    if (!r.ok) return [];
    let saida = [];
    for (const it of await r.json()) {
      const caminho = prefixo ? prefixo + '/' + it.name : it.name;
      saida = saida.concat(it.id ? [caminho] : await listar(caminho)); // sem id = pasta
    }
    return saida;
  };
  const todos = await listar('');
  if (todos.length) await fetch(`${API}/storage/v1/object/ponto-fotos`, { method: 'DELETE', headers: { ...h, 'Content-Type': 'application/json' }, body: JSON.stringify({ prefixes: todos }) });
  console.log('ok  fotos apagadas: ' + todos.length);
}

if (DESFAZER) {
  await apagarFotos();
  sql(ler('docs/ponto/99_rollback.sql') + "\ndelete from storage.buckets where id = 'ponto-fotos';", 'ponto removido do banco local');
  sql(ler('scripts/stubs-locais-desfazer.sql'), 'stubs desfeitos');
  console.log('Pronto. Os logins de teste continuam (não atrapalham).');
  process.exit(0);
}

sql(ler('scripts/stubs-locais.sql'), 'stubs do app antigo');
sql(ler('docs/ponto/01_ponto.sql'), 'docs/ponto/01_ponto.sql');

const pessoas = [
  { login: 'socio1', nome: 'Sócio 1', cargo: 'Gestor', perfil: 'gestor' },
  { login: 'socio2', nome: 'Sócio 2', cargo: 'Gestor', perfil: 'gestor' },
  { login: 'gestorteste', nome: 'Gestor Teste', cargo: 'Gestor', perfil: 'gestor' },
  { login: 'recepteste', nome: 'Recepção Teste', cargo: 'Recepção', perfil: 'recepcao' },
  { login: 'profa', nome: 'Professor A Teste', cargo: 'Professor', perfil: 'professor' },
  { login: 'profb', nome: 'Professor B Teste', cargo: 'Professor', perfil: 'professor' },
];
for (const p of pessoas) {
  const email = p.login + '@equipe.evolucaofit.app';
  let r = await fetch(API + '/auth/v1/admin/users', { method: 'POST', headers: { ...h, 'Content-Type': 'application/json' }, body: JSON.stringify({ email, password: SENHA, email_confirm: true }) });
  let user = await r.json();
  if (!r.ok) {
    if (!/already|registered|exists/i.test(JSON.stringify(user))) { console.error(p.login, user); process.exit(1); }
    const lista = await (await fetch(API + '/auth/v1/admin/users?per_page=500', { headers: h })).json();
    user = lista.users.find((u) => u.email === email);
  }
  r = await fetch(API + '/rest/v1/equipe?on_conflict=auth_user_id', {
    method: 'POST', headers: { ...h, 'Content-Type': 'application/json', Prefer: 'resolution=merge-duplicates,return=representation' },
    body: JSON.stringify({ nome: p.nome, cargo: p.cargo, perfil: p.perfil, ativo: true, auth_user_id: user.id }),
  });
  const linhas = await r.json();
  if (!r.ok || !linhas.length) { console.error('equipe', p.login, linhas); process.exit(1); }
  p.id = linhas[0].id;
  console.log(`ok  login ${p.login.padEnd(12)} senha ${SENHA}  (${p.perfil})`);
}

// selfie genérica das batidas de exemplo (as de verdade sobem pelo app)
const foto = Buffer.from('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', 'base64');
const up = await fetch(API + '/storage/v1/object/ponto-fotos/exemplo/selfie.jpg', { method: 'POST', headers: { ...h, 'Content-Type': 'image/jpeg', 'x-upsert': 'true' }, body: foto });
if (!up.ok) { console.error('Upload da selfie de exemplo falhou:', await up.text()); process.exit(1); }
console.log('ok  selfie de exemplo');

const id = Object.fromEntries(pessoas.map((p) => [p.login, p.id]));
sql(`
insert into public.ponto_redes (descricao, rede) values
  ('Teste: rede de casa 192.168.x', '192.168.0.0/16'), ('Teste: rede 10.x', '10.0.0.0/8'),
  ('Teste: rede 172.16-31.x', '172.16.0.0/12'), ('Teste: este PC', '127.0.0.0/8'), ('Teste: este PC (IPv6)', '::1/128')
on conflict (rede) do nothing;

-- escalas de segunda a sábado: A de manhã, B à tarde sem intervalo, recepção no meio
insert into public.ponto_escalas (equipe_id, dia_semana, entrada, saida, intervalo_min)
select e, d, ent::time, sai::time, iv from (values
  ('${id.profa}'::uuid, '06:00', '14:00', 60), ('${id.profb}'::uuid, '14:00', '20:00', 0),
  ('${id.recepteste}'::uuid, '07:00', '15:00', 60)) v(e, ent, sai, iv), generate_series(1, 6) d
on conflict (equipe_id, dia_semana) do update set entrada = excluded.entrada, saida = excluded.saida, intervalo_min = excluded.intervalo_min;
insert into public.ponto_salarios (equipe_id, salario_mensal) values
  ('${id.profa}', 2800), ('${id.profb}', 2400), ('${id.recepteste}', 2100)
on conflict (equipe_id) do update set salario_mensal = excluded.salario_mensal;

-- batidas de EXEMPLO dos últimos 14 dias (sem hoje): A pontual, B atrasa muito, recepção às vezes
delete from public.ponto_registros where foto_path = 'exemplo/selfie.jpg';
do \$\$
declare
  r record; atraso int; base timestamp;
begin
  perform setseed(0.42);
  for r in
    select s.equipe_id, s.entrada, s.saida, s.intervalo_min, d::date as dia,
           case s.equipe_id when '${id.profb}'::uuid then 0.6 when '${id.recepteste}'::uuid then 0.25 else 0.08 end as chance
      from public.ponto_escalas s
      cross join generate_series(current_date - 14, current_date - 1, interval '1 day') d
     where s.equipe_id in ('${id.profa}', '${id.profb}', '${id.recepteste}') and extract(dow from d) = s.dia_semana
  loop
    if r.equipe_id = '${id.profb}'::uuid and r.dia = current_date - 3 then continue; end if; -- uma falta
    atraso := case when random() < r.chance then 6 + floor(random() * 25)::int else floor(random() * 9)::int - 6 end;
    base := r.dia + r.entrada;
    insert into public.ponto_registros (equipe_id, tipo, registrado_em, foto_path)
    values (r.equipe_id, 'entrada', (base + make_interval(mins => atraso)) at time zone 'America/Sao_Paulo', 'exemplo/selfie.jpg');
    if r.intervalo_min > 0 then
      insert into public.ponto_registros (equipe_id, tipo, registrado_em, foto_path) values
        (r.equipe_id, 'saida_intervalo', (base + interval '4 hours') at time zone 'America/Sao_Paulo', 'exemplo/selfie.jpg'),
        (r.equipe_id, 'volta_intervalo', (base + interval '4 hours' + make_interval(mins => r.intervalo_min + case when random() < 0.15 then 12 else 0 end)) at time zone 'America/Sao_Paulo', 'exemplo/selfie.jpg');
    end if;
    insert into public.ponto_registros (equipe_id, tipo, registrado_em, foto_path)
    values (r.equipe_id, 'saida', (r.dia + r.saida + make_interval(mins => floor(random() * 6)::int)) at time zone 'America/Sao_Paulo', 'exemplo/selfie.jpg');
  end loop;
end \$\$;
`, 'Wi-Fi de teste, escalas, salários e 2 semanas de batidas de exemplo');

console.log('\nPronto. Agora ligue o app de teste:  node scripts/servidor-teste-push.mjs');

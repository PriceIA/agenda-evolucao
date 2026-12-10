// Edge Function: notificar-treino
// Chamada pelo trigger `notificar_treino_novo` (pg_net) a cada treino pendente cadastrado.
// Descobre o professor do treino, busca os aparelhos inscritos dele e manda um Web Push para cada um.
//
// Segredos (NUNCA no front, nunca no repositório):
//   WEBHOOK_SECRET   — igual ao segredo `notificar_treino_secret` do Vault
//   VAPID_KEYS_JSON  — saída de `node scripts/gerar-vapid.mjs` (JSON com publicKey/privateKey em JWK)
//   VAPID_CONTATO    — e-mail de contato exigido pelos serviços de push (mailto:...)
// SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY são injetados automaticamente pelo Supabase.

import { createClient } from 'npm:@supabase/supabase-js@2';
import * as webpush from 'jsr:@negrel/webpush@0.5.0';

type Treino = {
  id: string;
  aluno_nome: string;
  professor_id: string;
  status: string;
  data_inicio_desejada: string | null;
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

// Preparado uma vez por instância (não a cada chamada).
const vapidKeys = await webpush.importVapidKeys(
  JSON.parse(Deno.env.get('VAPID_KEYS_JSON') ?? 'null'),
  {
    extractable: false,
  },
);
const appServer = await webpush.ApplicationServer.new({
  contactInformation: Deno.env.get('VAPID_CONTATO') ?? 'mailto:contato@example.com',
  vapidKeys,
});
const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  {
    auth: { persistSession: false },
  },
);

function dataBR(iso: string | null) {
  if (!iso) return null;
  const [a, m, d] = iso.split('-');
  return `${d}/${m}/${a}`;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json(405, { erro: 'use POST' });
  if (req.headers.get('x-webhook-secret') !== Deno.env.get('WEBHOOK_SECRET')) {
    return json(401, { erro: 'segredo inválido' });
  }

  // lembrete_dias vem da rotina diária (pg_cron) de lembrete; sem ele é o aviso de treino novo.
  const { record, lembrete_dias } = (await req.json()) as {
    record?: Treino;
    lembrete_dias?: number;
  };
  if (!record?.professor_id) return json(400, { erro: 'payload sem record.professor_id' });
  if (record.status !== 'pendente')
    return json(200, { enviados: 0, motivo: 'treino não está pendente' });

  // professor_id aponta para equipe.id; a inscrição de push é por auth_user_id.
  const { data: prof, error: errProf } = await admin
    .from('equipe')
    .select('auth_user_id, nome, ativo')
    .eq('id', record.professor_id)
    .maybeSingle();
  if (errProf) return json(500, { erro: errProf.message });
  if (!prof?.auth_user_id || !prof.ativo)
    return json(200, { enviados: 0, motivo: 'professor sem login ou inativo' });

  const { data: subs, error: errSubs } = await admin
    .from('push_subscriptions')
    .select('id, endpoint, p256dh, auth')
    .eq('auth_user_id', prof.auth_user_id);
  if (errSubs) return json(500, { erro: errSubs.message });
  if (!subs?.length) return json(200, { enviados: 0, motivo: 'professor sem aparelho inscrito' });

  const quando = dataBR(record.data_inicio_desejada);
  const mensagem = JSON.stringify(
    lembrete_dias
      ? {
          title: 'Lembrete: treino para montar',
          body: `${record.aluno_nome} · pendente há ${lembrete_dias} dias`,
          url: '/treinos',
          tag: `treino-${record.id}`, // substitui o aviso anterior do mesmo treino em vez de empilhar
        }
      : {
          title: 'Treino novo para montar',
          body: `${record.aluno_nome}${quando ? ` · começa em ${quando}` : ''}`,
          url: '/treinos',
          tag: `treino-${record.id}`,
        },
  );

  let enviados = 0;
  const removidos: string[] = [];
  const falhas: string[] = [];

  await Promise.all(
    subs.map(async (s) => {
      try {
        await appServer
          .subscribe({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } })
          .pushTextMessage(mensagem, { urgency: webpush.Urgency.High, ttl: 60 * 60 * 24 });
        enviados++;
      } catch (e) {
        // 404/410 = o aparelho desinstalou o app ou revogou a permissão: a inscrição morreu.
        if (e instanceof webpush.PushMessageError && (e.isGone() || e.response.status === 404)) {
          removidos.push(s.id);
        } else {
          falhas.push(String(e));
        }
      }
    }),
  );

  if (removidos.length) await admin.from('push_subscriptions').delete().in('id', removidos);
  if (enviados) {
    await admin
      .from('push_subscriptions')
      .update({ ultimo_uso: new Date().toISOString() })
      .eq('auth_user_id', prof.auth_user_id);
  }

  console.log(
    `notificar-treino: ${lembrete_dias ? `lembrete ${lembrete_dias}d ` : ''}treino=${record.id} enviados=${enviados} removidos=${removidos.length} falhas=${falhas.length}`,
  );
  return json(200, { enviados, removidos: removidos.length, falhas });
});

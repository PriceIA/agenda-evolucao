// Edge Function pública (--no-verify-jwt). Única porta de entrada de leads.
// Usa SUPABASE_SERVICE_ROLE_KEY (secret do Supabase, nunca vai para o site).
// Secrets a cadastrar: IP_SALT (obrigatório, 16+ caracteres aleatórios) e SITE_ORIGIN (endereço do site no Netlify).
import { createClient } from 'jsr:@supabase/supabase-js@2'

const CORS = {
  'Access-Control-Allow-Origin': Deno.env.get('SITE_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers': 'content-type, apikey, authorization',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const json = (corpo: unknown, status = 200) =>
  new Response(JSON.stringify(corpo), { status, headers: { ...CORS, 'content-type': 'application/json' } })

const fone = (s: unknown) => {
  let d = String(s ?? '').replace(/\D/g, '')
  if (d.startsWith('55') && d.length > 11) d = d.slice(2)
  return /^\d{10,11}$/.test(d) ? d : null
}
const txt = (s: unknown, min: number, max: number) => {
  const t = String(s ?? '').trim()
  return t.length >= min && t.length <= max ? t : null
}
// "2026-02-31" passa na regex mas não existe: só vale se a data voltar igual
const dataReal = (d: string) => { const t = Date.parse(d + 'T12:00:00Z'); return !isNaN(t) && new Date(t).toISOString().slice(0, 10) === d }
const SALT = Deno.env.get('IP_SALT') ?? ''
// IP real: a Cloudflare do Supabase escreve cf-connecting-ip (não dá para forjar). O começo do
// x-forwarded-for PODE ser forjado, então, na falta do cf-connecting-ip, vale o ÚLTIMO valor.
const ipDe = (req: Request) =>
  req.headers.get('cf-connecting-ip')?.trim() ||
  req.headers.get('x-forwarded-for')?.split(',').pop()?.trim() || 'sem-ip'
async function sha(s: string) {
  const b = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s + SALT))
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('')
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS })
  if (req.method !== 'POST') return json({ erro: 'Método não permitido.' }, 405)
  // sem o "sal", o hash do IP poderia ser revertido (LGPD): melhor não aceitar nada
  if (SALT.length < 16) { console.error('agendar-cortesia: IP_SALT ausente'); return json({ erro: 'Agendamento indisponível agora.' }, 503) }

  let b: Record<string, unknown>
  try { b = await req.json() } catch { return json({ erro: 'Pedido inválido.' }, 400) }

  // anti-robô: campo escondido que gente de verdade não preenche
  if (b.site) return json({ ok: true }) // finge sucesso

  const nome = txt(b.nome, 2, 120), whatsapp = fone(b.whatsapp)
  const idade = Number(b.idade), objetivo = txt(b.objetivo, 3, 300), motivo = txt(b.motivo, 3, 300)
  const modalidade = txt(b.modalidade, 2, 30), dia = String(b.dia ?? ''), hora = String(b.hora ?? '')
  if (!nome || !whatsapp || !objetivo || !motivo || !modalidade) return json({ erro: 'Confira os campos obrigatórios.' }, 400)
  if (!Number.isInteger(idade) || idade < 8 || idade > 100) return json({ erro: 'Idade inválida.' }, 400)
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dia) || !/^\d{2}:\d{2}$/.test(hora) ||
      !dataReal(dia)) return json({ erro: 'Data ou hora inválida.' }, 400)
  if (b.consentimento !== true) return json({ erro: 'É preciso aceitar o uso dos dados.' }, 400)

  let rNome: string | null = null, rFone: string | null = null
  if (idade < 18) {
    rNome = txt(b.responsavel_nome, 2, 120); rFone = fone(b.responsavel_whatsapp)
    if (!rNome || !rFone) return json({ erro: 'Menores de 18 precisam do nome e WhatsApp do responsável.' }, 400)
  }

  const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!)
  const { data: ac } = await sb.from('academias').select('id').eq('slug', String(b.slug ?? 'evolucao')).eq('ativa', true).maybeSingle()
  if (!ac) return json({ erro: 'Academia não encontrada.' }, 404)

  // data: de hoje até 30 dias à frente (fuso de Brasília)
  const hojeBR = new Date(Date.now() - 3 * 3600_000).toISOString().slice(0, 10)
  const limite = new Date(Date.parse(hojeBR) + 30 * 86400_000).toISOString().slice(0, 10)
  if (dia < hojeBR || dia > limite) return json({ erro: 'Escolha uma data dentro dos próximos 30 dias.' }, 400)
  const dow = new Date(dia + 'T12:00:00Z').getUTCDay()
  const h = Number(hora.slice(0, 2)), min = Number(hora.slice(3))

  // o horário precisa existir de verdade
  if (modalidade === 'musculacao') {
    const { data: fer } = await sb.from('cortesia_feriados').select('dia').eq('academia_id', ac.id).eq('dia', dia).maybeSingle()
    const fim = dow === 0 || dow === 6 || !!fer
    const ok = min === 0 && (fim ? h >= 8 && h <= 11 : h >= 5 && h <= 22)
    if (!ok) return json({ erro: 'Horário indisponível.' }, 400)
  } else {
    const { data: g } = await sb.from('cortesia_grade').select('id').eq('academia_id', ac.id)
      .eq('modalidade', modalidade).eq('dia_semana', dow).eq('hora', hora + ':00').eq('ativo', true).maybeSingle()
    if (!g) return json({ erro: 'Essa aula não acontece nesse dia e horário.' }, 400)
  }

  // limites: 5 pedidos/hora por IP e 3 agendamentos ativos por WhatsApp
  const ip = await sha(ipDe(req))
  const { count: porIp } = await sb.from('leads_cortesia').select('id', { count: 'exact', head: true })
    .eq('ip_hash', ip).gte('created_at', new Date(Date.now() - 3600_000).toISOString())
  if ((porIp ?? 0) >= 5) return json({ erro: 'Muitos pedidos. Tente de novo mais tarde ou chame no WhatsApp.' }, 429)
  // freio geral contra robô que troca de IP: no máximo 30 agendamentos novos por hora no total
  const { count: total } = await sb.from('leads_cortesia').select('id', { count: 'exact', head: true })
    .gte('created_at', new Date(Date.now() - 3600_000).toISOString())
  if ((total ?? 0) >= 30) return json({ erro: 'Muitos pedidos agora. Chame a gente no WhatsApp.' }, 429)
  const { count: ativos } = await sb.from('leads_cortesia').select('id', { count: 'exact', head: true })
    .eq('academia_id', ac.id).eq('whatsapp', whatsapp).eq('status_visita', 'agendado').gte('dia', hojeBR)
  if ((ativos ?? 0) >= 3) return json({ erro: 'Você já tem 3 aulas marcadas. Fale com a recepção para mudar.' }, 429)

  const { error } = await sb.from('leads_cortesia').insert({
    academia_id: ac.id, nome, whatsapp, idade, objetivo, motivo, modalidade, dia, hora,
    responsavel_nome: rNome, responsavel_whatsapp: rFone, ip_hash: ip,
    origem: txt(b.origem, 1, 30) ?? 'link',
  })
  if (error) {
    if (error.code === '23505') return json({ erro: 'Você já marcou esse mesmo horário.' }, 409)
    console.error('agendar-cortesia', error.code)
    return json({ erro: 'Não foi possível agendar agora. Tente de novo.' }, 500)
  }
  return json({ ok: true })
})

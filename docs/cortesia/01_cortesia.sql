-- PASSO 2 — AULA CORTESIA: tabelas, segurança (RLS), histórico e limpeza de 90 dias.
-- Roda tudo de uma vez (begin/commit): se der erro no meio, NADA fica gravado.
-- Desfazer: 99_rollback.sql
--
-- Mudanças em relação à versão de teste (parte1):
--   * Não depende de meu_perfil()/minha_equipe_id(): essas funções existiam só no banco de
--     teste, NÃO em produção. Agora usa funções próprias com prefixo cortesia_.
--   * Ninguém (nem logado) ganha TRUNCATE/REFERENCES/TRIGGER nas tabelas novas.
--   * A visão do professor usa security_barrier.
--   * Quem vê nome/WhatsApp: toda a recepção + gestores da lista cortesia_acesso
--     (Felipe Polenta e Leonardo Neves). Os outros gestores veem só o resumo por dia (sem nomes).

begin;

create table public.academias (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]{2,40}$'),
  nome text not null,
  whatsapp text,
  ativa boolean not null default true,
  created_at timestamptz not null default now()
);
insert into public.academias (slug, nome, whatsapp) values ('evolucao','EvoluçãoFit','5512982803599');

alter table public.equipe add column academia_id uuid references public.academias(id);
update public.equipe set academia_id = (select id from public.academias where slug='evolucao') where academia_id is null;

-- ---------- funções de apoio (security definer, search_path fixo) ----------
create function public.cortesia_minha_academia_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select e.academia_id from public.equipe e where e.auth_user_id = auth.uid() and e.ativo limit 1
$$;
create function public.cortesia_meu_perfil()
returns text language sql stable security definer set search_path = '' as $$
  select e.perfil from public.equipe e where e.auth_user_id = auth.uid() and e.ativo limit 1
$$;
create function public.cortesia_meu_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select e.id from public.equipe e where e.auth_user_id = auth.uid() and e.ativo limit 1
$$;

-- Gestores que também veem os dados completos (nome e WhatsApp). A recepção vê sempre.
-- Para incluir/tirar alguém depois: insert/delete nesta tabela pelo SQL Editor.
create table public.cortesia_acesso (
  equipe_id uuid primary key references public.equipe(id) on delete cascade,
  criado_em timestamptz not null default now()
);
alter table public.cortesia_acesso enable row level security;
revoke all on public.cortesia_acesso from anon, authenticated;
insert into public.cortesia_acesso (equipe_id)
  select id from public.equipe where ativo and nome in ('Felipe Polenta', 'Leonardo Neves');

create function public.cortesia_ve_leads()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.equipe e
                  where e.auth_user_id = auth.uid() and e.ativo
                    and (e.perfil = 'recepcao'
                         or exists (select 1 from public.cortesia_acesso a where a.equipe_id = e.id)))
$$;

revoke all on function public.cortesia_minha_academia_id(), public.cortesia_meu_perfil(), public.cortesia_meu_id(), public.cortesia_ve_leads() from public, anon;
grant execute on function public.cortesia_minha_academia_id(), public.cortesia_meu_perfil(), public.cortesia_meu_id(), public.cortesia_ve_leads() to authenticated;

-- ---------- tabelas ----------
create table public.cortesia_grade (
  id uuid primary key default gen_random_uuid(),
  academia_id uuid not null references public.academias(id),
  modalidade text not null,
  dia_semana smallint not null check (dia_semana between 0 and 6), -- 0=domingo
  hora time not null,
  ativo boolean not null default true,
  unique (academia_id, modalidade, dia_semana, hora)
);

create table public.cortesia_feriados (
  academia_id uuid not null references public.academias(id),
  dia date not null,
  nome text,
  primary key (academia_id, dia)
);

create table public.leads_cortesia (
  id uuid primary key default gen_random_uuid(),
  academia_id uuid not null references public.academias(id),
  created_at timestamptz not null default now(),
  nome text not null check (char_length(nome) between 2 and 120),
  whatsapp text not null check (whatsapp ~ '^[0-9]{10,11}$'),
  idade smallint not null check (idade between 8 and 100),
  objetivo text not null check (char_length(objetivo) between 3 and 300),
  motivo text not null check (char_length(motivo) between 3 and 300),
  responsavel_nome text,
  responsavel_whatsapp text check (responsavel_whatsapp is null or responsavel_whatsapp ~ '^[0-9]{10,11}$'),
  modalidade text not null,
  dia date not null,
  hora time not null,
  status_visita text not null default 'agendado' check (status_visita in ('agendado','veio','faltou','cancelado')),
  resultado text not null default 'em_aberto' check (resultado in ('em_aberto','fechou','nao_fechou')),
  plano text check (plano is null or char_length(plano) <= 60),
  motivo_nao_fechou text check (motivo_nao_fechou is null or char_length(motivo_nao_fechou) <= 300),
  atendido_por uuid references public.equipe(id),
  consentimento_em timestamptz not null default now(),
  origem text default 'link',
  ip_hash text,
  apagar_em date not null,
  check (idade >= 18 or (responsavel_nome is not null and responsavel_whatsapp is not null))
);
create unique index leads_cortesia_unico on public.leads_cortesia (academia_id, whatsapp, dia, hora) where status_visita <> 'cancelado';
create index leads_cortesia_dia on public.leads_cortesia (academia_id, dia);
create index leads_cortesia_ip on public.leads_cortesia (ip_hash, created_at);
create index leads_cortesia_criado on public.leads_cortesia (created_at);

create function public.leads_definir_apagar_em() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.apagar_em is null then new.apagar_em := new.dia + 90; end if;
  return new;
end $$;
create trigger leads_apagar_em before insert on public.leads_cortesia
  for each row execute function public.leads_definir_apagar_em();

create table public.leads_historico (
  id bigint generated always as identity primary key,
  lead_id uuid not null,
  academia_id uuid not null,
  quando timestamptz not null default now(),
  quem uuid,
  campo text not null,
  de text,
  para text
);

create function public.leads_registrar_historico() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c text;
begin
  foreach c in array array['status_visita','resultado','plano','motivo_nao_fechou','atendido_por'] loop
    if to_jsonb(old)->>c is distinct from to_jsonb(new)->>c then
      insert into public.leads_historico (lead_id, academia_id, quem, campo, de, para)
      values (new.id, new.academia_id, public.cortesia_meu_id(), c, to_jsonb(old)->>c, to_jsonb(new)->>c);
    end if;
  end loop;
  return new;
end $$;
revoke all on function public.leads_registrar_historico(), public.leads_definir_apagar_em() from public, anon, authenticated;
create trigger leads_historico_trg after update on public.leads_cortesia
  for each row execute function public.leads_registrar_historico();

create table public.cortesia_resumo_mensal (
  academia_id uuid not null references public.academias(id),
  mes date not null,
  modalidade text not null,
  agendados int not null default 0,
  vieram int not null default 0,
  faltaram int not null default 0,
  fecharam int not null default 0,
  nao_fecharam int not null default 0,
  primary key (academia_id, mes, modalidade)
);

-- ---------- RLS ----------
alter table public.academias enable row level security;
alter table public.cortesia_grade enable row level security;
alter table public.cortesia_feriados enable row level security;
alter table public.leads_cortesia enable row level security;
alter table public.leads_historico enable row level security;
alter table public.cortesia_resumo_mensal enable row level security;

revoke all on public.academias, public.cortesia_grade, public.cortesia_feriados,
  public.leads_cortesia, public.leads_historico, public.cortesia_resumo_mensal from anon, authenticated;

grant select on public.academias, public.cortesia_grade, public.cortesia_feriados, public.cortesia_resumo_mensal to authenticated;
grant select, update (status_visita, resultado, plano, motivo_nao_fechou, atendido_por) on public.leads_cortesia to authenticated;
grant select on public.leads_historico to authenticated;

create policy academias_ver on public.academias for select to authenticated using (id = public.cortesia_minha_academia_id());
create policy grade_ver on public.cortesia_grade for select to authenticated using (academia_id = public.cortesia_minha_academia_id());
create policy feriados_ver on public.cortesia_feriados for select to authenticated using (academia_id = public.cortesia_minha_academia_id());
create policy resumo_ver on public.cortesia_resumo_mensal for select to authenticated
  using (academia_id = public.cortesia_minha_academia_id() and public.cortesia_meu_perfil() = 'gestor');

-- Professor e gestor fora da lista NÃO leem a tabela (tem WhatsApp).
create policy leads_ver on public.leads_cortesia for select to authenticated
  using (academia_id = public.cortesia_minha_academia_id() and public.cortesia_ve_leads());
create policy leads_atualizar on public.leads_cortesia for update to authenticated
  using (academia_id = public.cortesia_minha_academia_id() and public.cortesia_ve_leads())
  with check (academia_id = public.cortesia_minha_academia_id() and public.cortesia_ve_leads());
create policy historico_ver on public.leads_historico for select to authenticated
  using (academia_id = public.cortesia_minha_academia_id() and public.cortesia_ve_leads());
-- A Edge Function (service_role) ignora RLS mas não ignora grant:
grant select on public.academias, public.cortesia_grade, public.cortesia_feriados to service_role;
grant select, insert on public.leads_cortesia to service_role;
-- INSERT em leads: só a Edge Function agendar-cortesia (service_role). anon não tem grant.

-- Visão do professor: sem WhatsApp, sem responsável, sem motivo.
create view public.leads_cortesia_professor with (security_barrier) as
  select id, academia_id, nome, idade, objetivo, modalidade, dia, hora, status_visita
  from public.leads_cortesia
  where public.cortesia_meu_perfil() = 'professor'
    and academia_id = public.cortesia_minha_academia_id()
    and status_visita <> 'cancelado';
revoke all on public.leads_cortesia_professor from anon, authenticated;
grant select on public.leads_cortesia_professor to authenticated;

-- Resumo por dia para os gestores (sem nome, sem WhatsApp): quantos agendaram, vieram, fecharam.
create view public.cortesia_resumo_dia with (security_barrier) as
  select dia, modalidade,
         count(*) filter (where status_visita <> 'cancelado') as agendados,
         count(*) filter (where status_visita = 'veio')      as vieram,
         count(*) filter (where status_visita = 'faltou')    as faltaram,
         count(*) filter (where resultado = 'fechou')        as fecharam,
         count(*) filter (where resultado = 'nao_fechou')    as nao_fecharam
  from public.leads_cortesia
  where academia_id = public.cortesia_minha_academia_id()
    and (public.cortesia_meu_perfil() = 'gestor' or public.cortesia_ve_leads())
  group by dia, modalidade;
revoke all on public.cortesia_resumo_dia from anon, authenticated;
grant select on public.cortesia_resumo_dia to authenticated;

-- ---------- limpeza (90 dias): guarda só o resumo, apaga nome/WhatsApp ----------
create function public.limpar_leads_cortesia() returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  insert into public.cortesia_resumo_mensal (academia_id, mes, modalidade, agendados, vieram, faltaram, fecharam, nao_fecharam)
  select academia_id, date_trunc('month', dia)::date, modalidade, count(*),
    count(*) filter (where status_visita='veio'), count(*) filter (where status_visita='faltou'),
    count(*) filter (where resultado='fechou'), count(*) filter (where resultado='nao_fechou')
  from public.leads_cortesia where apagar_em < current_date
  group by 1,2,3
  on conflict (academia_id, mes, modalidade) do update set
    agendados = public.cortesia_resumo_mensal.agendados + excluded.agendados,
    vieram = public.cortesia_resumo_mensal.vieram + excluded.vieram,
    faltaram = public.cortesia_resumo_mensal.faltaram + excluded.faltaram,
    fecharam = public.cortesia_resumo_mensal.fecharam + excluded.fecharam,
    nao_fecharam = public.cortesia_resumo_mensal.nao_fecharam + excluded.nao_fecharam;
  delete from public.leads_historico where lead_id in (select id from public.leads_cortesia where apagar_em < current_date);
  delete from public.leads_cortesia where apagar_em < current_date;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.limpar_leads_cortesia() from public, anon, authenticated;

-- Agenda a limpeza todo dia às 03:00 de Brasília (06:00 UTC), se o pg_cron existir.
do $$ begin
  if exists (select 1 from pg_available_extensions where name='pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('limpar-leads-cortesia', '0 6 * * *', 'select public.limpar_leads_cortesia()');
  end if;
end $$;

-- ---------- grade de horários (do flyer; 0=dom ... 6=sáb). Musculação segue o horário de funcionamento ----------
insert into public.cortesia_grade (academia_id, modalidade, dia_semana, hora)
select a.id, v.m, v.d, v.h::time from public.academias a,
(values
 ('cross',1,'07:00'),('cross',3,'07:00'),('cross',5,'07:00'),('cross',2,'08:00'),('cross',4,'08:00'),('cross',2,'20:00'),('cross',4,'20:00'),
 ('zumba',2,'07:00'),('zumba',4,'07:00'),
 ('fitdance',2,'19:00'),('fitdance',4,'19:00'),
 ('muaythai',1,'19:30'),('muaythai',3,'09:30'),('muaythai',5,'09:30'),('muaythai',3,'19:30'),('muaythai',5,'19:30'),
 ('pilates',2,'09:00'),('pilates',4,'09:00'),('pilates',2,'18:00'),('pilates',4,'18:00'),
 ('jiujitsu',2,'21:00'),('jiujitsu',4,'21:00'),
 ('oficina',1,'08:00')
) v(m,d,h) where a.slug='evolucao'
on conflict do nothing;

commit;

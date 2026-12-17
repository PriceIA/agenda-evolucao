-- 01 — PONTO ELETRÔNICO: tabelas, RLS, bucket de fotos e funções.
-- Pedido do Pedro (14-15/12/2026). Idempotente (pode rodar de novo). Desfazer: 99_rollback.sql
-- RODAR ANTES de publicar o site com as telas "Ponto" e "Ponto — gestão".
--
-- Desenho de segurança (o JavaScript é só conveniência; quem garante é isto aqui):
--   * Ninguém grava batida direto na tabela. Só pela função ponto_bater(), que:
--       - usa o horário do SERVIDOR (now()), nunca o do celular;
--       - pega o IP de quem chamou e exige que bata com uma rede cadastrada (Wi-Fi da academia);
--       - exige a selfie já enviada para a pasta da própria pessoa no bucket.
--   * Funcionário vê só as próprias batidas e a própria escala. Gestor vê tudo.
--   * Salário fica numa tabela separada que SÓ o gestor lê (a equipe inteira lê a `equipe`,
--     então salário lá vazaria).
--   * Policies usam funções security definer com search_path fixo (regra do projeto: policy não
--     consulta direto outra tabela com RLS). As funções são próprias do ponto (ponto_meu_id,
--     ponto_eh_gestor) para não depender da assinatura das funções do Planejamento.
--   * Nenhuma tabela nova dá TRUNCATE/REFERENCES/TRIGGER a anon/authenticated (precedente da Ajuda).

-- ============================================================ helpers
create or replace function public.ponto_meu_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select e.id from public.equipe e where e.auth_user_id = auth.uid() and e.ativo limit 1
$$;

create or replace function public.ponto_eh_gestor()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.equipe e
                  where e.auth_user_id = auth.uid() and e.ativo and e.perfil = 'gestor')
$$;

-- IP real de quem chamou a API. Atrás do Supabase há Cloudflare: o cf-connecting-ip é
-- reescrito por ele (o cliente não consegue forjar). O x-forwarded-for PODE ser forjado no
-- começo da lista, por isso, na falta do cf-connecting-ip, vale o ÚLTIMO valor.
create or replace function public.ponto_ip_cliente()
returns inet language plpgsql stable security definer set search_path = '' as $$
declare
  h   json;
  v   text;
  xff text[];
begin
  h := nullif(current_setting('request.headers', true), '')::json;
  if h is null then return null; end if;
  v := nullif(trim(h->>'cf-connecting-ip'), '');
  if v is null then
    xff := string_to_array(h->>'x-forwarded-for', ',');
    v := nullif(trim(xff[array_length(xff, 1)]), '');
  end if;
  return v::inet;
exception when others then
  return null;
end;
$$;

-- Rede no formato em que é guardada: IPv4 exato (/32); IPv6 pela rede da casa (/64), porque o
-- final do IPv6 muda de aparelho para aparelho dentro do mesmo Wi-Fi.
create or replace function public.ponto_rede_de(p_ip inet)
returns cidr language sql immutable set search_path = '' as $$
  select case when family(p_ip) = 4 then set_masklen(p_ip, 32)::cidr
              else network(set_masklen(p_ip, 64))::cidr end
$$;

-- ============================================================ tabelas
-- Redes da academia (IPs públicos do Wi-Fi). Só gestor.
create table if not exists public.ponto_redes (
  id         uuid primary key default gen_random_uuid(),
  descricao  text not null check (length(trim(descricao)) between 1 and 80),
  rede       cidr not null unique,
  criado_em  timestamptz not null default now(),
  criado_por uuid references public.equipe(id) on delete set null
);

-- Escala por dia da semana (0 = domingo ... 6 = sábado). Funcionário lê a própria; gestor tudo.
create table if not exists public.ponto_escalas (
  equipe_id      uuid not null references public.equipe(id) on delete cascade,
  dia_semana     smallint not null check (dia_semana between 0 and 6),
  entrada        time not null,
  saida          time not null,
  intervalo_min  smallint not null default 0 check (intervalo_min between 0 and 300),
  tolerancia_min smallint not null default 5 check (tolerancia_min between 0 and 30),
  atualizado_em  timestamptz not null default now(),
  primary key (equipe_id, dia_semana),
  check (saida > entrada)
);

-- Salário. SÓ gestor (nem a própria pessoa lê por aqui).
create table if not exists public.ponto_salarios (
  equipe_id      uuid primary key references public.equipe(id) on delete cascade,
  salario_mensal numeric(10,2) not null check (salario_mensal >= 0),
  horas_mes      smallint not null default 220 check (horas_mes between 1 and 300),
  atualizado_em  timestamptz not null default now()
);

-- Batidas. Escrita SÓ pelas funções abaixo.
create table if not exists public.ponto_registros (
  id             uuid primary key default gen_random_uuid(),
  equipe_id      uuid not null references public.equipe(id) on delete cascade,
  tipo           text not null check (tipo in ('entrada','saida_intervalo','volta_intervalo','saida')),
  registrado_em  timestamptz not null default now(),
  foto_path      text not null,
  ip             inet,
  rede_id        uuid references public.ponto_redes(id) on delete set null,
  justificativa  text check (justificativa is null or length(justificativa) <= 500),
  justificado_em timestamptz,
  abonado        boolean not null default false,
  abonado_por    uuid references public.equipe(id) on delete set null,
  abonado_em     timestamptz,
  obs_gestor     text check (obs_gestor is null or length(obs_gestor) <= 500)
);
create index if not exists ponto_registros_equipe_data on public.ponto_registros (equipe_id, registrado_em desc);
create index if not exists ponto_registros_data on public.ponto_registros (registrado_em desc);

-- ============================================================ RLS + grants
alter table public.ponto_redes     enable row level security;
alter table public.ponto_escalas   enable row level security;
alter table public.ponto_salarios  enable row level security;
alter table public.ponto_registros enable row level security;

revoke all on public.ponto_redes, public.ponto_escalas, public.ponto_salarios, public.ponto_registros
  from anon, authenticated;

grant select, insert, update, delete on public.ponto_redes    to authenticated;
grant select, insert, update, delete on public.ponto_escalas  to authenticated;
grant select, insert, update, delete on public.ponto_salarios to authenticated;
grant select                         on public.ponto_registros to authenticated;  -- escrita só por função

drop policy if exists ponto_redes_gestor on public.ponto_redes;
create policy ponto_redes_gestor on public.ponto_redes for all to authenticated
  using (public.ponto_eh_gestor()) with check (public.ponto_eh_gestor());

drop policy if exists ponto_escalas_select on public.ponto_escalas;
create policy ponto_escalas_select on public.ponto_escalas for select to authenticated
  using (equipe_id = public.ponto_meu_id() or public.ponto_eh_gestor());
drop policy if exists ponto_escalas_insert on public.ponto_escalas;
create policy ponto_escalas_insert on public.ponto_escalas for insert to authenticated
  with check (public.ponto_eh_gestor());
drop policy if exists ponto_escalas_update on public.ponto_escalas;
create policy ponto_escalas_update on public.ponto_escalas for update to authenticated
  using (public.ponto_eh_gestor()) with check (public.ponto_eh_gestor());
drop policy if exists ponto_escalas_delete on public.ponto_escalas;
create policy ponto_escalas_delete on public.ponto_escalas for delete to authenticated
  using (public.ponto_eh_gestor());

drop policy if exists ponto_salarios_gestor on public.ponto_salarios;
create policy ponto_salarios_gestor on public.ponto_salarios for all to authenticated
  using (public.ponto_eh_gestor()) with check (public.ponto_eh_gestor());

drop policy if exists ponto_registros_select on public.ponto_registros;
create policy ponto_registros_select on public.ponto_registros for select to authenticated
  using (equipe_id = public.ponto_meu_id() or public.ponto_eh_gestor());

-- ============================================================ bucket das selfies (privado)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ponto-fotos', 'ponto-fotos', false, 1048576, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 1048576, allowed_mime_types = array['image/jpeg'];

-- Caminho obrigatório: <equipe_id>/<AAAA-MM-DD>/<aleatório>.jpg
drop policy if exists ponto_fotos_insert on storage.objects;
create policy ponto_fotos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'ponto-fotos' and (storage.foldername(name))[1] = public.ponto_meu_id()::text);
drop policy if exists ponto_fotos_select on storage.objects;
create policy ponto_fotos_select on storage.objects for select to authenticated
  using (bucket_id = 'ponto-fotos'
         and ((storage.foldername(name))[1] = public.ponto_meu_id()::text or public.ponto_eh_gestor()));
-- Sem UPDATE e sem DELETE pela API: a selfie de uma batida não pode ser trocada depois.

-- ============================================================ funções chamadas pelo app
-- IP/rede de quem chama: o gestor usa para cadastrar o Wi-Fi; o funcionário vê no erro.
create or replace function public.ponto_minha_rede()
returns json language plpgsql stable security definer set search_path = '' as $$
declare v_ip inet := public.ponto_ip_cliente();
begin
  if public.ponto_meu_id() is null then
    raise exception 'Sua conta não está vinculada à equipe.' using errcode = '42501';
  end if;
  return json_build_object(
    'ip', host(v_ip),
    'rede', case when v_ip is null then null else public.ponto_rede_de(v_ip)::text end,
    'cadastrada', exists (select 1 from public.ponto_redes r where v_ip <<= r.rede));
end;
$$;

create or replace function public.ponto_cadastrar_rede_atual(p_descricao text)
returns public.ponto_redes language plpgsql volatile security definer set search_path = '' as $$
declare
  v_ip inet := public.ponto_ip_cliente();
  v_row public.ponto_redes;
begin
  if not public.ponto_eh_gestor() then
    raise exception 'Só o gestor cadastra redes.' using errcode = '42501';
  end if;
  if v_ip is null then
    raise exception 'Não foi possível descobrir o IP desta conexão.' using errcode = 'P0001';
  end if;
  insert into public.ponto_redes (descricao, rede, criado_por)
  values (coalesce(nullif(trim(p_descricao), ''), 'Wi-Fi da academia'), public.ponto_rede_de(v_ip), public.ponto_meu_id())
  on conflict (rede) do update set descricao = excluded.descricao
  returning * into v_row;
  return v_row;
end;
$$;

create or replace function public.ponto_bater(p_tipo text, p_foto_path text)
returns public.ponto_registros language plpgsql volatile security definer set search_path = '' as $$
declare
  v_eq   uuid := public.ponto_meu_id();
  v_ip   inet := public.ponto_ip_cliente();
  v_rede uuid;
  v_row  public.ponto_registros;
begin
  if v_eq is null then
    raise exception 'Sua conta não está vinculada à equipe.' using errcode = '42501';
  end if;
  if p_tipo not in ('entrada','saida_intervalo','volta_intervalo','saida') then
    raise exception 'Tipo de batida inválido.' using errcode = '22023';
  end if;
  select r.id into v_rede from public.ponto_redes r where v_ip <<= r.rede limit 1;
  if v_rede is null then
    -- prefixo FORA_DA_REDE: o app reconhece e mostra o IP para o gestor cadastrar, se for o caso
    raise exception 'FORA_DA_REDE:%', coalesce(host(v_ip), 'desconhecido') using errcode = 'P0001';
  end if;
  if p_foto_path is null or split_part(p_foto_path, '/', 1) <> v_eq::text
     or not exists (select 1 from storage.objects o
                     where o.bucket_id = 'ponto-fotos' and o.name = p_foto_path
                       and o.created_at > now() - interval '10 minutes') then
    raise exception 'SEM_FOTO' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.ponto_registros r
              where r.equipe_id = v_eq and r.registrado_em > now() - interval '1 minute') then
    raise exception 'MUITO_RAPIDO' using errcode = 'P0001';
  end if;
  insert into public.ponto_registros (equipe_id, tipo, foto_path, ip, rede_id)
  values (v_eq, p_tipo, p_foto_path, v_ip, v_rede)
  returning * into v_row;
  return v_row;
end;
$$;

-- Funcionário justifica a PRÓPRIA batida (até 7 dias depois). Não muda horário.
create or replace function public.ponto_justificar(p_id uuid, p_texto text)
returns public.ponto_registros language plpgsql volatile security definer set search_path = '' as $$
declare v_row public.ponto_registros;
begin
  update public.ponto_registros r
     set justificativa = nullif(left(trim(p_texto), 500), ''), justificado_em = now()
   where r.id = p_id and r.equipe_id = public.ponto_meu_id()
     and r.registrado_em > now() - interval '7 days'
  returning * into v_row;
  if v_row.id is null then
    raise exception 'Batida não encontrada ou fora do prazo de 7 dias.' using errcode = '42501';
  end if;
  return v_row;
end;
$$;

-- Gestor abona (desconsidera o atraso no relatório) e/ou anota. Não muda horário nem apaga.
create or replace function public.ponto_abonar(p_id uuid, p_abonar boolean, p_obs text)
returns public.ponto_registros language plpgsql volatile security definer set search_path = '' as $$
declare v_row public.ponto_registros;
begin
  if not public.ponto_eh_gestor() then
    raise exception 'Só o gestor abona batidas.' using errcode = '42501';
  end if;
  update public.ponto_registros r
     set abonado = coalesce(p_abonar, false),
         abonado_por = case when p_abonar then public.ponto_meu_id() end,
         abonado_em  = case when p_abonar then now() end,
         obs_gestor  = nullif(left(trim(p_obs), 500), '')
   where r.id = p_id
  returning * into v_row;
  if v_row.id is null then
    raise exception 'Batida não encontrada.' using errcode = 'P0002';
  end if;
  return v_row;
end;
$$;

revoke all on function public.ponto_meu_id(), public.ponto_eh_gestor(), public.ponto_ip_cliente(),
  public.ponto_rede_de(inet), public.ponto_minha_rede(), public.ponto_cadastrar_rede_atual(text),
  public.ponto_bater(text, text), public.ponto_justificar(uuid, text), public.ponto_abonar(uuid, boolean, text)
  from public, anon;
-- as policies chamam meu_id/eh_gestor como `authenticated`; o app chama as 5 abaixo
grant execute on function public.ponto_meu_id(), public.ponto_eh_gestor() to authenticated;
grant execute on function public.ponto_minha_rede(), public.ponto_cadastrar_rede_atual(text),
  public.ponto_bater(text, text), public.ponto_justificar(uuid, text), public.ponto_abonar(uuid, boolean, text)
  to authenticated;

-- ============================================================ conferência
select tablename, rowsecurity from pg_tables
 where schemaname = 'public' and tablename like 'ponto\_%' order by 1;            -- 4 linhas, todas true
select tablename, policyname, cmd from pg_policies
 where (schemaname = 'public' and tablename like 'ponto\_%')
    or (schemaname = 'storage' and policyname like 'ponto\_fotos%') order by 1, 2;  -- 9 linhas
select id, public, file_size_limit from storage.buckets where id = 'ponto-fotos';  -- public = false

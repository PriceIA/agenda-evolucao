-- Teste do 01_ponto.sql num Postgres LOCAL com imitação do Supabase (auth.uid, storage, papéis).
-- NÃO rodar em produção. Cada bloco imprime OK ou falha com erro.
\set ON_ERROR_STOP 1
create or replace function pg_temp.como(p_uid text, p_ip text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p_uid, false);
  perform set_config('request.headers', json_build_object('cf-connecting-ip', p_ip, 'x-forwarded-for', '6.6.6.6, '||p_ip)::text, false);
end $$;
\set G '10000000-0000-0000-0000-000000000001'
\set P '10000000-0000-0000-0000-000000000002'
\set R '10000000-0000-0000-0000-000000000003'

-- 1) Gestor cadastra a rede atual (IPv4 e IPv6 /64)
select pg_temp.como(:'G', '200.10.20.30'); set role authenticated;
select (public.ponto_cadastrar_rede_atual('Wi-Fi recepção')).rede = '200.10.20.30/32' as ok_ipv4;
reset role; select pg_temp.como(:'G', '2804:14c:1:2:aaaa:bbbb:cccc:dddd'); set role authenticated;
select (public.ponto_cadastrar_rede_atual('Wi-Fi IPv6')).rede = '2804:14c:1:2::/64' as ok_ipv6;
reset role;

-- 2) Professor NÃO cadastra rede, NÃO lê redes nem salários
select pg_temp.como(:'P', '200.10.20.30'); set role authenticated;
do $$ begin perform public.ponto_cadastrar_rede_atual('x'); raise exception 'FALHOU: professor cadastrou rede';
exception when insufficient_privilege then raise notice 'OK professor barrado no cadastro de rede'; end $$;
select count(*) = 0 as ok_prof_nao_ve_redes from public.ponto_redes;
select count(*) = 0 as ok_prof_nao_ve_salarios from public.ponto_salarios;
do $$ begin insert into public.ponto_salarios values ('00000000-0000-0000-0000-0000000000b1', 9999); raise exception 'FALHOU';
exception when insufficient_privilege then raise notice 'OK professor não grava salário'; end $$;
-- não grava batida direto na tabela
do $$ begin insert into public.ponto_registros(equipe_id,tipo,foto_path) values ('00000000-0000-0000-0000-0000000000b1','entrada','x'); raise exception 'FALHOU';
exception when insufficient_privilege then raise notice 'OK insert direto barrado'; end $$;
reset role;

-- 3) Batida sem foto é recusada; foto na pasta de OUTRA pessoa é recusada pelo storage
select pg_temp.como(:'P', '200.10.20.30'); set role authenticated;
do $$ begin perform public.ponto_bater('entrada', '00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg'); raise exception 'FALHOU';
exception when raise_exception then if sqlerrm = 'SEM_FOTO' then raise notice 'OK sem foto recusada'; else raise; end if; end $$;
do $$ begin insert into storage.objects(bucket_id,name) values ('ponto-fotos','00000000-0000-0000-0000-0000000000c1/2026-12-15/x.jpg'); raise exception 'FALHOU';
exception when insufficient_privilege then raise notice 'OK foto na pasta alheia barrada'; end $$;
insert into storage.objects(bucket_id,name) values ('ponto-fotos','00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg');
-- 4) Fora da rede: recusada com o IP na mensagem
reset role; select pg_temp.como(:'P', '177.1.1.1'); set role authenticated;
do $$ begin perform public.ponto_bater('entrada', '00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg'); raise exception 'FALHOU';
exception when raise_exception then if sqlerrm = 'FORA_DA_REDE:177.1.1.1' then raise notice 'OK fora da rede (usou o ÚLTIMO do x-forwarded-for / cf-connecting-ip)'; else raise; end if; end $$;
-- x-forwarded-for forjado no começo NÃO engana
reset role;
select set_config('request.jwt.claim.sub', :'P', false), set_config('request.headers', '{"x-forwarded-for":"200.10.20.30, 177.1.1.1"}', false);
set role authenticated;
do $$ begin perform public.ponto_bater('entrada', '00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg'); raise exception 'FALHOU: IP forjado passou';
exception when raise_exception then if sqlerrm like 'FORA_DA_REDE:%' then raise notice 'OK IP forjado no começo do x-forwarded-for não passa'; else raise; end if; end $$;
-- 5) Na rede (IPv4 e IPv6 de outro aparelho no mesmo /64): passa; horário é do servidor
reset role; select pg_temp.como(:'P', '200.10.20.30'); set role authenticated;
select (public.ponto_bater('entrada', '00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg')).tipo = 'entrada' as ok_bateu;
do $$ begin perform public.ponto_bater('saida', '00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg'); raise exception 'FALHOU';
exception when raise_exception then if sqlerrm = 'MUITO_RAPIDO' then raise notice 'OK duas batidas em menos de 1 min barradas'; else raise; end if; end $$;
select count(*) = 1 as ok_prof_ve_a_propria from public.ponto_registros;
select public.ponto_minha_rede()->>'cadastrada' = 'true' as ok_minha_rede;
-- justifica a própria
select (public.ponto_justificar((select id from public.ponto_registros limit 1), 'Trânsito')).justificativa = 'Trânsito' as ok_justificou;
-- não abona
do $$ begin perform public.ponto_abonar((select id from public.ponto_registros limit 1), true, null); raise exception 'FALHOU';
exception when insufficient_privilege then raise notice 'OK professor não abona'; end $$;
reset role;
select pg_temp.como(:'P', '2804:14c:1:2:1111:2222:3333:4444'); update public.ponto_registros set registrado_em = registrado_em - interval '2 min';
set role authenticated;
select (public.ponto_bater('saida', '00000000-0000-0000-0000-0000000000b1/2026-12-15/a.jpg')).tipo = 'saida' as ok_ipv6_mesma_rede;
reset role;

-- 6) Recepção não vê batidas do professor nem a foto dele
select pg_temp.como(:'R', '200.10.20.30'); set role authenticated;
select count(*) = 0 as ok_recep_nao_ve_batidas_alheias from public.ponto_registros;
select count(*) = 0 as ok_recep_nao_ve_foto_alheia from storage.objects;
select count(*) = 0 as ok_recep_nao_ve_escalas_alheias from public.ponto_escalas;
reset role;

-- 7) Gestor vê tudo, grava escala/salário, abona
select pg_temp.como(:'G', '1.1.1.1'); set role authenticated;
select count(*) = 2 as ok_gestor_ve_batidas from public.ponto_registros;
select count(*) = 1 as ok_gestor_ve_fotos from storage.objects;
insert into public.ponto_escalas(equipe_id,dia_semana,entrada,saida,intervalo_min) values ('00000000-0000-0000-0000-0000000000b1',1,'06:00','14:00',60) returning 'ok_escala' as ok;
insert into public.ponto_salarios(equipe_id,salario_mensal) values ('00000000-0000-0000-0000-0000000000b1',2800) returning 'ok_salario' as ok;
select (public.ponto_abonar((select id from public.ponto_registros order by registrado_em limit 1), true, 'Atestado')).abonado as ok_abonou;
reset role;
-- 8) professor lê a PRÓPRIA escala, mas não o salário
select pg_temp.como(:'P', '200.10.20.30'); set role authenticated;
select count(*) = 1 as ok_prof_ve_escala from public.ponto_escalas;
select count(*) = 0 as ok_prof_nao_ve_salario from public.ponto_salarios;
reset role;
-- 9) anon não tem nada
set role anon;
do $$ begin perform count(*) from public.ponto_registros; raise exception 'FALHOU';
exception when insufficient_privilege then raise notice 'OK anon barrado'; end $$;
do $$ begin perform public.ponto_minha_rede(); raise exception 'FALHOU';
exception when insufficient_privilege then raise notice 'OK anon não chama função'; end $$;
reset role;

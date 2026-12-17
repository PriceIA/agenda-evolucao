-- 99 — DESFAZ o 01_ponto.sql. ⚠️ APAGA todas as batidas, escalas, salários e redes do ponto.
-- Antes de rodar, se houver dado que importa, exporte: select * from public.ponto_registros;
-- As FOTOS do bucket não somem com SQL: apague pelo painel (Storage → ponto-fotos → selecionar
-- tudo → Delete) e só depois remova o bucket.

drop function if exists public.ponto_abonar(uuid, boolean, text);
drop function if exists public.ponto_justificar(uuid, text);
drop function if exists public.ponto_bater(text, text);
drop function if exists public.ponto_cadastrar_rede_atual(text);
drop function if exists public.ponto_minha_rede();

drop policy if exists ponto_fotos_insert on storage.objects;
drop policy if exists ponto_fotos_select on storage.objects;

drop table if exists public.ponto_registros;
drop table if exists public.ponto_salarios;
drop table if exists public.ponto_escalas;
drop table if exists public.ponto_redes;

drop function if exists public.ponto_rede_de(inet);
drop function if exists public.ponto_ip_cliente();
drop function if exists public.ponto_eh_gestor();
drop function if exists public.ponto_meu_id();
-- (bucket) depois de esvaziar pelo painel: delete from storage.buckets where id = 'ponto-fotos';

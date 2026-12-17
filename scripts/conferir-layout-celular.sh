#!/usr/bin/env bash
# Confere se o layout oficial do celular continua no index.html.
# Motivo (2026-12-17): a barra de abas foi feita numa branch, o Ponto entrou na main
# por outra branch, e o app oficial ficou sem a barra. Este teste roda em todo PR e
# falha se alguém (pessoa ou IA) remover uma destas peças sem querer.
set -u
f="${1:-index.html}"
falhou=0
conf(){ if grep -qF -- "$2" "$f"; then echo "ok   $1"; else echo "FALTA $1  (procurei: $2)"; falhou=1; fi; }
conf "barra de abas no HTML"            'id="tabbar"'
conf "função que monta a barra"          'function renderTabbar('
conf "abas fixas Agenda/Ponto/Rodízio/Treinos" "const BARRA_PRIORIDADE=['agenda','ponto','rodizio','treinos'"
conf "tela inteira no iPhone"            'viewport-fit=cover'
conf "app instalado sem barra do Safari" 'name="apple-mobile-web-app-capable" content="yes"'
conf "faixa da hora branca (app)"        'name="apple-mobile-web-app-status-bar-style" content="default"'
conf "faixa da hora branca (Safari)"     'name="theme-color" content="#FFFFFF"'
conf "barra respeita a área segura"      'env(safe-area-inset-bottom'
conf "#app ocupa a tela real"            '#app{position:fixed;inset:0'
conf "página cresce até o fim da tela"   '.app-content>.page.active{flex:1 0 auto}'
if [ $falhou -ne 0 ]; then
  echo; echo "O layout do celular foi alterado. Se foi de propósito, atualize este script e o CLAUDE.md (seção Layout do celular)."; exit 1
fi

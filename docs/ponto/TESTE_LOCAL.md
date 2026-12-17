# Testar o ponto eletrônico no PC (Supabase local) com os sócios

Tudo roda no seu PC, no Supabase **local** do v2 (Docker). Nada chega na produção: o servidor de
teste troca, só na memória, o endereço do Supabase de produção pelo local, e os scripts se recusam
a rodar se o Supabase não for o local.

## Ligar (cerca de 5 minutos)

0. Abra o **Docker Desktop** e espere ficar verde.

1. **PowerShell 1** (banco local):
   ```powershell
   cd C:\Projetos\agenda-evolucao-v2
   npx supabase start
   ```

2. **PowerShell 2** (app de teste). Só na **primeira vez**:
   ```powershell
   cd C:\Projetos
   git clone -b feat/ponto-eletronico https://github.com/PriceIA/agenda-evolucao agenda-ponto-teste
   ```
   Depois, todas as vezes:
   ```powershell
   cd C:\Projetos\agenda-ponto-teste
   git pull
   node scripts\ponto-local.mjs
   node scripts\servidor-teste-push.mjs
   ```
   O primeiro comando prepara o banco (pode rodar quantas vezes quiser, não duplica nada). O
   segundo deixa o app no ar e mostra os endereços. Se o Windows perguntar sobre o firewall do
   Node, marque **Redes privadas** e permita: é isso que deixa o celular abrir o app.

3. Abra:
   - no PC: **http://localhost:5600**
   - no celular, **no mesmo Wi-Fi do PC**: o endereço `http://192.168.x.x:5600` que o servidor mostrou

## Logins de teste (senha de todos: `teste123456`)

| login | perfil | para quê |
|---|---|---|
| `socio1`, `socio2` | gestor | ver o relatório, escalas, salários e Wi-Fi |
| `profa` | professor | pontual (escala 06:00–14:00) |
| `profb` | professor | atrasa muito e tem 1 falta (14:00–20:00): aparece em vermelho |
| `recepteste` | recepção | atrasa às vezes (07:00–15:00) |

As duas últimas semanas já vêm com batidas de **exemplo** (todas com a mesma selfie genérica),
para o relatório não abrir vazio. As batidas que vocês fizerem hoje usam a foto de verdade.

## Roteiro do teste (10 minutos)

1. **Celular, como `profa`:** menu → Ponto → "Registrar entrada" → "Abrir câmera" → selfie →
   aparece "Entrada registrada às HH:MM". Repita com outro tipo (ex.: Saída p/ intervalo):
   antes de 1 minuto o app recusa ("Espere um minuto").
2. **PC, como `socio1`:** menu → Ponto — gestão → Relatório. O Professor B tem que estar em
   vermelho. Toque nele, depois num dia, e veja as batidas. Toque no Professor A → dia de hoje → a
   selfie tirada no passo 1 aparece. Teste "Abonar / anotar".
3. **Escalas e salários:** edite a escala de alguém e o salário; volte ao Relatório e veja o
   "Resumo para a folha" mudar.
4. **Wi-Fi da academia:** remova "Teste: rede de casa 192.168.x" e tente bater pelo celular: tem que
   recusar mostrando o IP do celular. Para voltar, rode de novo `node scripts\ponto-local.mjs`.
5. **Celular, como `profb` ou `recepteste`:** o item "Ponto — gestão" não aparece no menu, e só
   aparecem as próprias batidas.

## Diferenças do teste local para a produção (normal, não é defeito)

- **Câmera:** no celular, por `http://` o navegador não deixa abrir a câmera **dentro** do app, então
  o botão vira "Abrir câmera" e usa a câmera do próprio celular. Em produção (`https://`) a câmera
  abre dentro da tela, com a moldura do rosto.
- **Wi-Fi:** em casa cada aparelho tem o próprio IP (192.168.x.x), por isso o teste libera a faixa
  inteira. Na academia todo mundo sai para a internet pelo mesmo IP, e o gestor cadastra só ele.
- **Avisos de treino:** se a chave de push do v2 não estiver no PC, o cartão de avisos aparece como
  "não configurado". Não atrapalha o ponto.

## Desligar e desfazer

- Desligar: `Ctrl+C` no PowerShell 2; `npx supabase stop` no PowerShell 1.
- Tirar o ponto do banco local: `node scripts\ponto-local.mjs --desfazer` (apaga fotos, tabelas e
  funções do ponto **só do banco local**).

## Depois que os sócios aprovarem

Siga `docs/ponto/PUBLICAR.md`: SQL `00` e `01` no Supabase de produção **antes** do merge. Até lá, a
prévia da Vercel deste PR abre o app, mas as telas do Ponto mostram erro de carregamento: ela usa o
banco de produção, onde as tabelas ainda não existem.

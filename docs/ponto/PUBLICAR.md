# Publicar: ponto eletrônico (selfie + Wi-Fi da academia)

Branch `feat/ponto-eletronico`. Banco testado num Postgres local com imitação do Supabase
(`teste_local.sql`: todos os casos OK) e telas testadas no Chrome com dados falsos (celular e
desktop, sem erro no console). **Nada foi feito em produção.** A ORDEM IMPORTA: o banco antes do
site, senão as telas "Ponto" mostram erro de carregamento.

| # | Quem | O quê | Faz o quê | Desfazer |
|---|------|-------|-----------|----------|
| 1 | Pedro (SQL Editor) | `00_conferir_antes.sql` | só lê: confere `equipe.id` uuid e lista os gestores | — |
| 2 | Pedro (SQL Editor) | `01_ponto.sql` | 4 tabelas `ponto_*` com RLS, bucket privado `ponto-fotos`, funções | `99_rollback.sql` (tirar o site antes) |
| 3 | Claude | merge na `main` → Vercel publica | itens "Ponto" (todos) e "Ponto — gestão" (só gestor) no menu | `git revert` do merge |
| 4 | Gestor, **na academia, no Wi-Fi** | Ponto — gestão → Wi-Fi da academia → "Cadastrar esta rede" | libera as batidas daquela rede | botão "Remover" |
| 5 | Gestor | Ponto — gestão → Escalas e salários → Editar cada pessoa | horários por dia + salário (só o gestor vê) | editar de novo |

## Teste de 3 minutos (depois do passo 5)

1. Celular de um professor **no Wi-Fi**: Ponto → Registrar entrada → selfie → aparece "Entrada
   registrada às HH:MM".
2. O mesmo celular **só com dados móveis**: Registrar → recusa com "Você não está no Wi-Fi da
   academia" e mostra o IP.
3. Gestor: Ponto — gestão → Relatório → abrir o professor → tocar no dia de hoje → a selfie aparece.
4. Recepção/professor: o item "Ponto — gestão" não aparece no menu.

## Cuidados que valem saber
- **IP da internet da academia pode mudar** (operadora com IP dinâmico). Sintoma: ninguém consegue
  bater e a mensagem mostra um IP novo. Correção: gestor, no Wi-Fi, cadastra a rede de novo.
  Com IPv6 a rede é guardada pelo bloco /64 da academia (cada celular tem um final diferente).
- **O IP vem do cabeçalho `cf-connecting-ip`** que a Cloudflare do Supabase escreve (o celular não
  consegue forjar). Se um dia o Supabase mudar isso, o sintoma é "IP desconhecido" para todos.
- Fotos: bucket privado, 1 MB no máximo, só JPEG; gestor vê por link de 10 min. Ainda **não há
  limpeza automática** das fotos antigas (combinado na LGPD: apagar depois de ~90 dias). Apagar pela
  API exige Edge Function: fica como próxima etapa.
- Se a batida falhar depois do upload (ex.: duas em menos de 1 minuto), a selfie fica órfã no
  bucket. Inofensivo; some junto com a limpeza de fotos antigas.
- Ponto oficial: a CLT só obriga controle de ponto acima de 20 funcionários. Se este app virar o
  ponto oficial, precisa seguir a Portaria 671/2021 (REP-P). Confirmar com o contador.

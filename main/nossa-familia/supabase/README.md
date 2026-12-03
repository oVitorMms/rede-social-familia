# Banco de dados — Nossa Família (Etapa 2)

Este diretório contém todo o backend de banco: tabelas, regras de negócio,
segurança (RLS), Storage, Realtime e agendamento.
O passo a passo completo e ilustrado (criar conta, projeto, etc.) estará no
`GUIA_DE_CONFIGURACAO.md`, entregue junto com a interface. Aqui está o essencial
para executar e conferir esta etapa.

## 1. Pré-requisitos

1. Um projeto criado no [Supabase](https://supabase.com) (plano gratuito basta).
2. Acesso ao **SQL Editor** (menu lateral esquerdo do painel do projeto).

Não é necessário instalar nada no computador para esta etapa.

## 2. Ordem de execução

Execute **um arquivo por vez, na ordem**, colando o conteúdo no SQL Editor
(`New query` → colar → `Run`). Cada um deve terminar com *Success*.

| # | Arquivo | O que faz |
|---|---------|-----------|
| 1 | `migrations/0001_core.sql` | Configurações da família, perfis, membros, papéis, código secreto |
| 2 | `migrations/0002_feed.sql` | Publicações, imagens, comentários, reações, enquetes, `get_feed` |
| 3 | `migrations/0003_calendar.sql` | Eventos, presenças, lista colaborativa |
| 4 | `migrations/0004_movies.sql` | Rodadas, sugestões, votos, assistidos, notas, encerramento |
| 5 | `migrations/0005_pets_professionals.sql` | Pets e guia de profissionais |
| 6 | `migrations/0006_storage.sql` | Buckets privados e políticas de arquivos |
| 7 | `migrations/0007_realtime.sql` | Liga o Realtime nas tabelas necessárias |
| 8 | `migrations/0008_cron.sql` | Agenda o encerramento automático (**exige pg_cron ligado**, ver abaixo) |

Os arquivos são idempotentes: se der erro no meio, corrija e execute o
mesmo arquivo de novo.

> **Ainda não existe a migração 0009** (boletim mensal). Ela será entregue na
> Etapa 6, junto com a tela correspondente.

### Ativar o pg_cron (antes do arquivo 0008)

`Database` → `Extensions` → pesquise **pg_cron** → ligue o interruptor.
Depois execute o `0008_cron.sql`. Se esquecer, o arquivo avisa com uma
mensagem clara e não altera nada.

## 3. Configuração inicial (uma vez)

### 3.1 Definir o código secreto da família

No SQL Editor (escolha um código **com 8 ou mais caracteres**; letras
maiúsculas/minúsculas e espaços nas pontas são ignorados na comparação):

```sql
update public.family_settings
   set access_code_hash = extensions.crypt(lower(btrim('COLOQUE-SEU-CODIGO-AQUI')),
                                            extensions.gen_salt('bf'))
 where id = true;
```

O código fica guardado **apenas como hash**. Não escreva o código em nenhum
arquivo do projeto nem no GitHub. Depois que existir um administrador, ele
poderá trocar o código pelo painel (função `admin_set_family_code`).

### 3.2 Criar o primeiro administrador

1. Cadastre-se normalmente no app (isso será possível a partir da Etapa 4).
2. Depois, no SQL Editor:

```sql
select public.bootstrap_first_admin('seu-email@exemplo.com');
```

A função só funciona **se ainda não houver nenhum administrador** e não pode
ser chamada pelo navegador.

## 4. Como conferir se deu certo

1. **Tabelas:** `Table Editor` deve listar as tabelas (profiles, posts, events,
   movie_rounds...) todas com o ícone de **RLS ativada**.
2. **Uma rodada de filme aberta:**
   ```sql
   select id, status, closes_at at time zone 'America/Sao_Paulo' as fecha_em
     from public.movie_rounds;
   ```
   Deve haver 1 linha com `status = open` e fechamento no próximo sábado, 15:00.
3. **Buckets:** `Storage` deve listar `avatars`, `posts`, `pets`, `movies`,
   todos **privados**.
4. **Cron** (se executou o 0008): `select jobname, schedule, active from cron.job;`
5. **Testes de segurança:** abra `tests/rls_tests.sql`, siga as instruções do
   cabeçalho e execute. Todas as linhas devem começar com `PASS`.
   Rode isto **antes de usar o app de verdade** (o teste assume o banco vazio).

## 5. Modelo de segurança em resumo

| Quem | O que pode |
|------|-----------|
| Anônimo (sem login) | Nada, exceto ler o nome da família (tela de login) |
| Autenticado que **não** entrou com o código | Nada; apenas resgatar o código |
| Membro | Ler tudo da família; criar posts, comentários, enquetes, eventos; sugerir e votar em filmes; editar o próprio perfil; editar/excluir **o que é seu** |
| Administrador | Tudo do membro + moderar (excluir posts/comentários/eventos alheios), encerrar rodadas, resolver empates, gerenciar membros, trocar o código, ver uso de armazenamento |

Regras garantidas **pelo banco** (não dependem do JavaScript):

- Um voto por enquete e um voto por rodada de filme (chave primária).
- Uma reação por pessoa por publicação (chave primária + função atômica).
- Uma única rodada aberta por vez (índice único parcial).
- Enquete com 2 a 5 opções (restrições + gatilho verificado no commit).
- O papel do usuário só muda por funções administrativas; ninguém se promove.
- Nunca é possível remover ou rebaixar o **último administrador**.
- Votos e sugestões só são aceitos com a rodada aberta e dentro do prazo.
- Limite de 5 tentativas erradas do código por usuário (e 20 no total) a cada 15 min.

## 6. Decisões assumidas nesta etapa

Você pediu para seguir minhas recomendações; estas foram as escolhas.
Todas podem ser mudadas sem refazer o projeto.

| # | Decisão |
|---|---------|
| 1 | Código da família: resgate **após o cadastro**, comparado no servidor (SQL), com limite de tentativas |
| 2 | Funções de servidor em **JavaScript** (a Edge Function do TMDB, na Etapa 5) |
| 3 | Buckets **privados** com URLs assinadas |
| 4 | Ex-membros: conteúdo **mantido**, mostrado como "ex-membro" |
| 5 | Pets: qualquer membro cadastra e edita; exclui quem cadastrou ou admin. Profissionais: qualquer membro cadastra; edita/exclui o autor ou admin |
| 6 | Votos de enquete **públicos** entre os membros (aparece quem votou); voto definitivo |
| 7 | Filmes: pode **trocar o voto** enquanto a rodada está aberta; pode votar no próprio filme |
| 8 | Fechamento: sábado **15:00**, fuso `America/Sao_Paulo` (alterável em `family_settings`); nova rodada abre na hora |
| 9 | Boletim: calculado sob demanda (Etapa 6) |
| 10 | Tamanhos de roupa/calçado visíveis a toda a família |
| 11 | Extras (PWA, `.ics`, link de mapas): serão feitos nas etapas de interface |

Empate: a rodada fica `tied`, a **nova rodada abre normalmente** e o admin resolve
o empate quando quiser (`admin_resolve_tie`). Rodada sem nenhum voto fecha
sem vencedor.

## 7. Limitações conhecidas desta etapa

- **Nada aqui foi executado em um Supabase real.** O ambiente em que o código
  foi escrito não tem PostgreSQL. Foi feita apenas verificação estática. A
  execução dos arquivos e do `rls_tests.sql` por você é o que valida a etapa.
  Se algum arquivo der erro, envie a mensagem exata e eu corrijo.
- O limite de tentativas do código protege contra adivinhação, mas a segurança
  real depende de um **código longo e não óbvio** (mínimo 8 caracteres).
- `select *` em `family_settings` falha de propósito (o hash do código não é
  legível). No JS, selecione as colunas pelo nome.
- Apagar publicações ou fotos deixa arquivos órfãos se o navegador não conseguir
  removê-los. Use `admin_list_storage_orphans()` e o app (Etapa 5/6) para limpar.
- A remoção de um membro **não apaga a conta** dele no Supabase Auth: ele deixa
  de ter acesso a qualquer dado, mas o login continua existindo.
- Realtime: eventos de exclusão carregam só o id; a interface tratará isso.

## 8. Dicionário rápido de funções (chamadas via `supabase.rpc`)

| Função | Quem chama | Uso |
|--------|-----------|-----|
| `redeem_family_code(p_code)` | autenticado | Entrar na família. Devolve `{ok, reason}` |
| `get_feed(p_limit, p_cursor_created_at, p_cursor_id, p_post_id)` | membro | Feed completo em 1 requisição |
| `set_reaction(p_post_id, p_value)` | membro | `1` curtir / `-1` descurtir (repetir remove). Devolve a reação atual |
| `create_poll(p_question, p_options)` | membro | Cria enquete (2–5 opções) |
| `list_family_members(p_include_removed)` | membro | Membros + perfis |
| `admin_close_round(p_round_id)` | admin | Encerra a rodada aberta |
| `admin_resolve_tie(p_round_id, p_suggestion_id)` | admin | Decide empate |
| `admin_set_round_close(p_round_id, p_closes_at)` | admin | Reagenda o fechamento |
| `admin_set_member_role / admin_remove_member / admin_reinstate_member` | admin | Gestão de membros |
| `admin_set_family_code(p_code)` | admin | Troca o código |
| `admin_storage_usage() / admin_database_size() / admin_list_storage_orphans()` | admin | Monitoramento |
| `public_family_name()` | qualquer um | Nome na tela de login |

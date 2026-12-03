-- =====================================================================
-- rls_tests.sql — testes de segurança e regras de negócio
--
-- COMO USAR
--   1. Execute TODAS as migrações (0001 a 0007; a 0008 é opcional).
--   2. Cole este arquivo inteiro no SQL Editor e clique em Run.
--   3. O resultado final é uma lista "PASS ..." / "FAIL ...".
--      Qualquer FAIL indica uma regra que NÃO está sendo respeitada.
--
-- ATENÇÃO: rode em um projeto RECÉM-CRIADO, antes de usar o app de verdade.
--   Alguns testes assumem banco e Storage vazios (contagens exatas) e usam
--   a rodada de filme aberta existente.
--
-- LENDO O RESULTADO: o relatório aparece como MENSAGEM DE ERRO ao final
--   ("RESULTADO DOS TESTES"). O erro é proposital: ele aborta a transação
--   e garante que nada fique salvo. Se depois o editor reclamar de
--   "current transaction is aborted", execute somente:  rollback;
--
-- SEGURANÇA DO TESTE
--   Tudo roda dentro de uma transação que termina em ROLLBACK: nada
--   do que é criado aqui permanece no banco (usuários de teste, posts...).
--   Se o editor interromper no meio, rode o bloco "LIMPEZA" no fim do arquivo.
--
-- Atores (usuários de teste, e-mails @teste.invalid):
--   A = admin | B, C = membros | D = autenticado SEM ser membro | E = novo
-- =====================================================================

begin;

-- ---------- Funções auxiliares (criadas dentro da transação) ----------
create function public._t_log(p_label text, p_ok boolean) returns void
language plpgsql as $$
begin
  perform set_config('t.results',
    coalesce(current_setting('t.results', true), '')
    || case when p_ok then 'PASS  ' else 'FAIL  ' end || p_label || E'\n', true);
end $$;

-- Passa a agir como um usuário autenticado (role authenticated + JWT sub)
create function public._t_as(p_uid uuid) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
end $$;

create function public._t_anon() returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
end $$;

create function public._t_reset() returns void
language plpgsql as $$
begin
  reset role;
end $$;

-- Espera que o comando FALHE (erro de permissão, RLS, constraint...)
create function public._t_fails(p_label text, p_sql text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
    perform public._t_log(p_label, false);
  exception when others then
    perform public._t_log(p_label, true);
  end;
end $$;

-- Espera que o comando afete exatamente N linhas (RLS silenciosa = 0)
create function public._t_rows(p_label text, p_sql text, p_expected int) returns void
language plpgsql as $$
declare v int;
begin
  begin
    execute p_sql;
    get diagnostics v = row_count;
    perform public._t_log(p_label || ' (linhas=' || v || ')', v = p_expected);
  exception when others then
    perform public._t_log(p_label || ' (erro inesperado: ' || sqlerrm || ')', false);
  end;
end $$;

-- Espera que um SELECT devolva exatamente N
create function public._t_count(p_label text, p_sql text, p_expected bigint) returns void
language plpgsql as $$
declare v bigint;
begin
  begin
    execute p_sql into v;
    perform public._t_log(p_label || ' (valor=' || v || ')', v = p_expected);
  exception when others then
    perform public._t_log(p_label || ' (erro inesperado: ' || sqlerrm || ')', false);
  end;
end $$;

-- Espera que o comando funcione sem erro
create function public._t_works(p_label text, p_sql text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
    perform public._t_log(p_label, true);
  exception when others then
    perform public._t_log(p_label || ' (erro: ' || sqlerrm || ')', false);
  end;
end $$;

-- ---------- Preparação (como administrador do banco) ----------
insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
select v.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       v.email, '', '{}'::jsonb, jsonb_build_object('full_name', v.nome), now(), now()
from (values
  ('00000000-0000-4000-8000-00000000000a'::uuid, 'a@teste.invalid', 'Ana Admin'),
  ('00000000-0000-4000-8000-00000000000b'::uuid, 'b@teste.invalid', 'Bruno Membro'),
  ('00000000-0000-4000-8000-00000000000c'::uuid, 'c@teste.invalid', 'Carla Membro'),
  ('00000000-0000-4000-8000-00000000000d'::uuid, 'd@teste.invalid', 'Daniel Estranho'),
  ('00000000-0000-4000-8000-00000000000e'::uuid, 'e@teste.invalid', 'Elisa Nova')
) as v(id, email, nome);

insert into public.family_members (user_id, role) values
  ('00000000-0000-4000-8000-00000000000a', 'admin'),
  ('00000000-0000-4000-8000-00000000000b', 'member'),
  ('00000000-0000-4000-8000-00000000000c', 'member');

-- Código de teste (substitui o real DENTRO da transação; o rollback restaura)
update public.family_settings
   set access_code_hash = extensions.crypt('segredo-de-teste', extensions.gen_salt('bf'))
 where id = true;

-- Conteúdo criado por B e A
insert into public.posts (id, author_id, body) values
  ('00000000-0000-4000-8000-000000001001', '00000000-0000-4000-8000-00000000000b', 'Post do Bruno');
insert into public.comments (id, post_id, author_id, body) values
  ('00000000-0000-4000-8000-000000002001', '00000000-0000-4000-8000-000000001001',
   '00000000-0000-4000-8000-00000000000b', 'Comentário do Bruno');

-- ======================= T01 — Perfis automáticos =======================
select public._t_count('T01 trigger criou 5 perfis de teste',
  $q$select count(*) from public.profiles where id::text like '00000000-0000-4000-8000-00000000000_'$q$, 5);

-- ======================= T02 — Acesso por papel =======================
select public._t_anon();
select public._t_fails('T02a anônimo NÃO lê posts', $q$select * from public.posts$q$);
select public._t_fails('T02b anônimo NÃO lê profiles', $q$select * from public.profiles$q$);
select public._t_count('T02c anônimo lê nome da família (função pública)',
  $q$select count(*) from (select public.public_family_name()) t where public_family_name is not null$q$, 1);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000d');   -- D: autenticado, não-membro
select public._t_count('T02d não-membro vê 0 posts', $q$select count(*) from public.posts$q$, 0);
select public._t_count('T02e não-membro vê 0 comentários', $q$select count(*) from public.comments$q$, 0);
select public._t_fails('T02f não-membro NÃO cria post',
  $q$insert into public.posts (author_id, body) values ('00000000-0000-4000-8000-00000000000d', 'invasão')$q$);
select public._t_count('T02h não-membro recebe 0 itens em get_feed',
  $q$select count(*) from public.get_feed(20)$q$, 0);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000b');   -- B: membro
select public._t_count('T02i membro vê o post', $q$select count(*) from public.posts$q$, 1);
select public._t_count('T02j get_feed devolve 1 post para membro', $q$select count(*) from public.get_feed(20)$q$, 1);
select public._t_reset();

-- ======================= T03 — Papéis e escalonamento =======================
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_fails('T03a membro NÃO altera o próprio papel (update direto)',
  $q$update public.family_members set role = 'admin' where user_id = '00000000-0000-4000-8000-00000000000b'$q$);
select public._t_fails('T03b membro NÃO insere em family_members',
  $q$insert into public.family_members (user_id, role) values ('00000000-0000-4000-8000-00000000000d', 'admin')$q$);
select public._t_fails('T03c membro NÃO usa admin_set_member_role',
  $q$select public.admin_set_member_role('00000000-0000-4000-8000-00000000000b', 'admin')$q$);
select public._t_fails('T03d membro NÃO define o código da família',
  $q$select public.admin_set_family_code('novocodigo123')$q$);
select public._t_fails('T03e membro NÃO executa bootstrap_first_admin',
  $q$select public.bootstrap_first_admin('b@teste.invalid')$q$);
select public._t_fails('T03f membro NÃO lê o hash do código',
  $q$select access_code_hash from public.family_settings$q$);
select public._t_fails('T03g membro NÃO lê access_attempts',
  $q$select * from public.access_attempts$q$);
select public._t_reset();

-- ======================= T04 — Perfis =======================
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_rows('T04a membro edita o PRÓPRIO perfil',
  $q$update public.profiles set nickname = 'Bru' where id = '00000000-0000-4000-8000-00000000000b'$q$, 1);
select public._t_rows('T04b membro NÃO edita perfil de OUTRO',
  $q$update public.profiles set nickname = 'hack' where id = '00000000-0000-4000-8000-00000000000c'$q$, 0);
select public._t_fails('T04c membro NÃO insere perfil',
  $q$insert into public.profiles (id, full_name) values (gen_random_uuid(), 'fantasma')$q$);
select public._t_reset();

-- ======================= T05 — Posts e comentários =======================
select public._t_as('00000000-0000-4000-8000-00000000000c');   -- C
select public._t_rows('T05a C NÃO edita post de B',
  $q$update public.posts set body = 'alterado' where id = '00000000-0000-4000-8000-000000001001'$q$, 0);
select public._t_rows('T05b C NÃO exclui post de B',
  $q$delete from public.posts where id = '00000000-0000-4000-8000-000000001001'$q$, 0);
select public._t_rows('T05c C NÃO exclui comentário de B',
  $q$delete from public.comments where id = '00000000-0000-4000-8000-000000002001'$q$, 0);
select public._t_fails('T05d C NÃO cria post em nome de B',
  $q$insert into public.posts (author_id, body) values ('00000000-0000-4000-8000-00000000000b', 'falso')$q$);
select public._t_works('T05e C comenta',
  $q$insert into public.comments (post_id, body) values ('00000000-0000-4000-8000-000000001001', 'Oi!')$q$);
select public._t_fails('T05f C NÃO altera o tipo do post (coluna sem permissão)',
  $q$update public.posts set type = 'poll' where id = '00000000-0000-4000-8000-000000001001'$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000b');   -- B autor
select public._t_rows('T05g autor edita o próprio post',
  $q$update public.posts set body = 'Editado' where id = '00000000-0000-4000-8000-000000001001'$q$, 1);
select public._t_count('T05h edição marcou edited_at',
  $q$select count(*) from public.posts where id = '00000000-0000-4000-8000-000000001001' and edited_at is not null$q$, 1);
select public._t_fails('T05i autor NÃO troca o autor do post',
  $q$update public.posts set author_id = '00000000-0000-4000-8000-00000000000c' where id = '00000000-0000-4000-8000-000000001001'$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000a');   -- A admin
select public._t_rows('T05j admin exclui comentário de outro (moderação)',
  $q$delete from public.comments where id = '00000000-0000-4000-8000-000000002001'$q$, 1);
select public._t_reset();

-- ======================= T06 — Reações =======================
select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_count('T06a curtir => 1',
  $q$select public.set_reaction('00000000-0000-4000-8000-000000001001', 1::smallint)$q$, 1);
select public._t_count('T06b curtir de novo remove => 0',
  $q$select public.set_reaction('00000000-0000-4000-8000-000000001001', 1::smallint)$q$, 0);
select public._t_count('T06c descurtir => -1',
  $q$select public.set_reaction('00000000-0000-4000-8000-000000001001', -1::smallint)$q$, -1);
select public._t_count('T06d curtir substitui a descurtida => 1',
  $q$select public.set_reaction('00000000-0000-4000-8000-000000001001', 1::smallint)$q$, 1);
select public._t_count('T06e existe só UMA linha de reação do usuário',
  $q$select count(*) from public.reactions where user_id = '00000000-0000-4000-8000-00000000000c'$q$, 1);
select public._t_fails('T06f valor inválido é rejeitado',
  $q$select public.set_reaction('00000000-0000-4000-8000-000000001001', 5::smallint)$q$);
select public._t_fails('T06g NÃO reage em nome de outro',
  $q$insert into public.reactions (post_id, user_id, value) values ('00000000-0000-4000-8000-000000001001', '00000000-0000-4000-8000-00000000000b', 1)$q$);
select public._t_reset();

-- ======================= T07 — Enquetes =======================
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_fails('T07a enquete com 1 opção é rejeitada',
  $q$select public.create_poll('Pergunta?', array['só uma'])$q$);
select public._t_fails('T07b enquete com 6 opções é rejeitada',
  $q$select public.create_poll('Pergunta?', array['1','2','3','4','5','6'])$q$);
select public._t_works('T07c enquete com 3 opções é criada',
  $q$select public.create_poll('Pizza ou churrasco?', array['Pizza','Churrasco','Lasanha'])$q$);
select public._t_reset();

-- ids da enquete criada (guardados em variáveis de sessão da transação)
select set_config('t.poll', (select p.post_id::text from public.polls p limit 1), true);
select set_config('t.opt1', (select o.id::text from public.poll_options o where o.position = 0 limit 1), true);
select set_config('t.opt2', (select o.id::text from public.poll_options o where o.position = 1 limit 1), true);

select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_works('T07d C vota',
  format($q$insert into public.poll_votes (poll_id, option_id) values (%L, %L)$q$,
         current_setting('t.poll'), current_setting('t.opt1')));
select public._t_fails('T07e C NÃO vota duas vezes na mesma enquete',
  format($q$insert into public.poll_votes (poll_id, option_id) values (%L, %L)$q$,
         current_setting('t.poll'), current_setting('t.opt2')));
select public._t_fails('T07f C NÃO altera o voto',
  $q$update public.poll_votes set option_id = option_id$q$);
select public._t_fails('T07g C NÃO apaga o voto',
  $q$delete from public.poll_votes$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_fails('T07h NÃO existe 6ª opção (posição duplicada/fora de 0-4)',
  format($q$
    do $d$ begin
      insert into public.poll_options (poll_id, label, position) values (%L, 'x4', 3);
      insert into public.poll_options (poll_id, label, position) values (%L, 'x5', 4);
      insert into public.poll_options (poll_id, label, position) values (%L, 'x6', 4);
    end $d$;$q$, current_setting('t.poll'), current_setting('t.poll'), current_setting('t.poll')));
select public._t_fails('T07h2 NÃO é possível criar enquete sem 2 opções contornando create_poll',
  $q$
    do $d$
    declare v uuid := gen_random_uuid();
    begin
      set constraints all immediate;
      insert into public.posts (id, type) values (v, 'poll');
      insert into public.polls (post_id, question) values (v, 'Q?');
      insert into public.poll_options (poll_id, label, position) values (v, 'única', 0);
    end $d$;$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_count('T07i get_feed traz a enquete com 3 opções',
  $q$select jsonb_array_length(poll -> 'options') from public.get_feed(20) where type = 'poll'$q$, 3);
select public._t_count('T07j get_feed conta 1 voto total',
  $q$select (poll ->> 'total_votes')::bigint from public.get_feed(20) where type = 'poll'$q$, 1);
select public._t_reset();

-- ======================= T08 — Eventos =======================
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_works('T08a membro cria evento',
  $q$insert into public.events (id, title, event_date, category)
     values ('00000000-0000-4000-8000-000000003001', 'Churrasco', current_date + 7, 'churrasco')$q$);
select public._t_fails('T08b categoria inválida é rejeitada',
  $q$insert into public.events (title, event_date, category) values ('X', current_date, 'festa_secreta')$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_rows('T08c outro membro NÃO edita evento alheio',
  $q$update public.events set title = 'Hack' where id = '00000000-0000-4000-8000-000000003001'$q$, 0);
select public._t_rows('T08d outro membro NÃO exclui evento alheio',
  $q$delete from public.events where id = '00000000-0000-4000-8000-000000003001'$q$, 0);
select public._t_works('T08e C confirma presença',
  $q$insert into public.event_attendees (event_id, status) values ('00000000-0000-4000-8000-000000003001', 'going')$q$);
select public._t_rows('T08f C altera a própria resposta',
  $q$update public.event_attendees set status = 'maybe' where event_id = '00000000-0000-4000-8000-000000003001'$q$, 1);
select public._t_fails('T08g C NÃO responde por B',
  $q$insert into public.event_attendees (event_id, user_id, status) values ('00000000-0000-4000-8000-000000003001', '00000000-0000-4000-8000-00000000000b', 'going')$q$);
select public._t_works('T08h C adiciona item à lista',
  $q$insert into public.event_items (event_id, description) values ('00000000-0000-4000-8000-000000003001', 'Refrigerante')$q$);
select public._t_count('T08i item registrou C como autor automaticamente',
  $q$select count(*) from public.event_items where added_by = '00000000-0000-4000-8000-00000000000c'$q$, 1);
select public._t_fails('T08j C NÃO adiciona item em nome de B',
  $q$insert into public.event_items (event_id, description, added_by) values ('00000000-0000-4000-8000-000000003001', 'Falso', '00000000-0000-4000-8000-00000000000b')$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_rows('T08k criador do evento exclui item de outro membro',
  $q$delete from public.event_items where description = 'Refrigerante'$q$, 1);
select public._t_reset();

-- ======================= T09 — Filmes =======================
select public._t_count('T09a existe exatamente 1 rodada aberta',
  $q$select count(*) from public.movie_rounds where status = 'open'$q$, 1);
select public._t_fails('T09b NÃO é possível criar 2ª rodada aberta (índice único)',
  $q$insert into public.movie_rounds (status, closes_at) values ('open', now() + interval '1 day')$q$);

select set_config('t.round', (select id::text from public.movie_rounds where status = 'open'), true);

select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_works('T09c B sugere filme',
  format($q$insert into public.movie_suggestions (id, round_id, tmdb_id, title)
            values ('00000000-0000-4000-8000-000000004001', %L, 603, 'Matrix')$q$, current_setting('t.round')));
select public._t_fails('T09d B NÃO sugere um segundo filme na rodada',
  format($q$insert into public.movie_suggestions (round_id, tmdb_id, title) values (%L, 604, 'Matrix 2')$q$,
         current_setting('t.round')));
select public._t_fails('T09e poster_path inválido (URL externa) é rejeitado',
  format($q$insert into public.movie_suggestions (round_id, title, poster_path) values (%L, 'Z', 'http://evil.com/x.jpg')$q$,
         current_setting('t.round')));
select public._t_works('T09f B vota no próprio filme',
  format($q$insert into public.movie_votes (round_id, suggestion_id) values (%L, '00000000-0000-4000-8000-000000004001')$q$,
         current_setting('t.round')));
select public._t_fails('T09g B NÃO insere segundo voto',
  format($q$insert into public.movie_votes (round_id, suggestion_id) values (%L, '00000000-0000-4000-8000-000000004001')$q$,
         current_setting('t.round')));
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_works('T09h C sugere outro filme',
  format($q$insert into public.movie_suggestions (id, round_id, tmdb_id, title)
            values ('00000000-0000-4000-8000-000000004002', %L, 13, 'Forrest Gump')$q$, current_setting('t.round')));
select public._t_works('T09i C vota no filme de C',
  format($q$insert into public.movie_votes (round_id, suggestion_id) values (%L, '00000000-0000-4000-8000-000000004002')$q$,
         current_setting('t.round')));
select public._t_fails('T09j membro NÃO encerra rodada',
  $q$select public.admin_close_round()$q$);
select public._t_fails('T09k membro NÃO insere em watched_movies',
  $q$insert into public.watched_movies (title, watched_on) values ('Fraude', current_date)$q$);
select public._t_reset();

-- Empate 1x1: admin encerra => 'tied' e abre nova rodada
select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_count('T09l encerrar com empate devolve resultado "tied"',
  $q$select count(*) from (select public.admin_close_round() as r) t where r ->> 'result' = 'tied'$q$, 1);
select public._t_reset();

select public._t_count('T09m rodada antiga ficou com status tied',
  format($q$select count(*) from public.movie_rounds where id = %L and status = 'tied'$q$, current_setting('t.round')), 1);
select public._t_count('T09n nova rodada aberta foi criada (apenas 1)',
  $q$select count(*) from public.movie_rounds where status = 'open'$q$, 1);

select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_fails('T09o NÃO é possível votar em rodada encerrada (A ainda não tinha votado)',
  format($q$insert into public.movie_votes (round_id, user_id, suggestion_id)
            values (%L, '00000000-0000-4000-8000-00000000000a', '00000000-0000-4000-8000-000000004001')$q$,
         current_setting('t.round')));
select public._t_reset();
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_fails('T09p membro NÃO resolve empate',
  format($q$select public.admin_resolve_tie(%L, '00000000-0000-4000-8000-000000004001')$q$, current_setting('t.round')));
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_fails('T09r admin NÃO resolve com filme que não estava empatado',
  format($q$select public.admin_resolve_tie(%L, gen_random_uuid())$q$, current_setting('t.round')));
select public._t_works('T09q admin resolve o empate escolhendo um dos empatados',
  format($q$select public.admin_resolve_tie(%L, '00000000-0000-4000-8000-000000004001')$q$, current_setting('t.round')));
select public._t_reset();

select public._t_count('T09s filme foi para a galeria de assistidos',
  $q$select count(*) from public.watched_movies where title = 'Matrix'$q$, 1);

select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_works('T09t C avalia o filme',
  $q$insert into public.movie_ratings (watched_movie_id, rating) select id, 5 from public.watched_movies limit 1$q$);
select public._t_fails('T09u nota fora de 1-5 é rejeitada',
  $q$update public.movie_ratings set rating = 9$q$);
select public._t_works('T09v C atualiza a nota',
  $q$update public.movie_ratings set rating = 4$q$);
select public._t_count('T09w média e contagem na view',
  $q$select rating_count from public.watched_movies_with_stats where title = 'Matrix'$q$, 1);
select public._t_reset();

-- Rodada com vencedor único (nova rodada aberta): B sugere e vota => vence
select set_config('t.round2', (select id::text from public.movie_rounds where status = 'open'), true);
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_works('T09x B sugere na nova rodada',
  format($q$insert into public.movie_suggestions (id, round_id, title)
            values ('00000000-0000-4000-8000-000000004003', %L, 'Filme manual')$q$, current_setting('t.round2')));
select public._t_works('T09y B vota',
  format($q$insert into public.movie_votes (round_id, suggestion_id) values (%L, '00000000-0000-4000-8000-000000004003')$q$,
         current_setting('t.round2')));
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_count('T09z encerramento com vencedor único => "winner"',
  $q$select count(*) from (select public.admin_close_round() as r) t where r ->> 'result' = 'winner'$q$, 1);
select public._t_reset();
select public._t_count('T09zz filme vencedor foi arquivado',
  $q$select count(*) from public.watched_movies where title = 'Filme manual'$q$, 1);

-- ======================= T10 — Pets e profissionais =======================
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_works('T10a membro cadastra pet',
  $q$insert into public.pets (id, name, species) values ('00000000-0000-4000-8000-000000005001', 'Rex', 'Cachorro')$q$);
select public._t_works('T10b membro cadastra profissional',
  $q$insert into public.professionals (id, name, category, phone)
     values ('00000000-0000-4000-8000-000000006001', 'João Eletricista', 'eletricista', '(45) 99999-0000')$q$);
select public._t_fails('T10c telefone inválido é rejeitado',
  $q$insert into public.professionals (name, phone) values ('X', 'abc')$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_rows('T10d outro membro edita o pet (perfil coletivo)',
  $q$update public.pets set description = 'Fofo' where id = '00000000-0000-4000-8000-000000005001'$q$, 1);
select public._t_rows('T10e outro membro NÃO exclui o pet',
  $q$delete from public.pets where id = '00000000-0000-4000-8000-000000005001'$q$, 0);
select public._t_rows('T10f outro membro NÃO edita profissional alheio',
  $q$update public.professionals set notes = 'x' where id = '00000000-0000-4000-8000-000000006001'$q$, 0);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_rows('T10g admin exclui profissional de outro',
  $q$delete from public.professionals where id = '00000000-0000-4000-8000-000000006001'$q$, 1);
select public._t_reset();

-- ======================= T11 — Storage =======================
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_works('T11a membro envia na PRÓPRIA pasta (avatars)',
  $q$insert into storage.objects (bucket_id, name) values ('avatars', '00000000-0000-4000-8000-00000000000b/avatar.jpg')$q$);
select public._t_fails('T11b membro NÃO envia na pasta de OUTRO',
  $q$insert into storage.objects (bucket_id, name) values ('avatars', '00000000-0000-4000-8000-00000000000c/avatar.jpg')$q$);
select public._t_fails('T11c membro NÃO envia em bucket inexistente na política',
  $q$insert into storage.objects (bucket_id, name) values ('secreto', '00000000-0000-4000-8000-00000000000b/x.jpg')$q$);
select public._t_works('T11d membro envia foto de pet existente',
  $q$insert into storage.objects (bucket_id, name) values ('pets', '00000000-0000-4000-8000-000000005001/foto.jpg')$q$);
select public._t_fails('T11e NÃO envia em pasta de pet inexistente',
  $q$insert into storage.objects (bucket_id, name) values ('pets', '00000000-0000-4000-8000-0000000fffff/foto.jpg')$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000d');
select public._t_fails('T11f não-membro NÃO envia nem na própria pasta',
  $q$insert into storage.objects (bucket_id, name) values ('posts', '00000000-0000-4000-8000-00000000000d/x.jpg')$q$);
select public._t_count('T11g não-membro NÃO enxerga arquivos',
  $q$select count(*) from storage.objects where bucket_id in ('avatars','posts','pets','movies')$q$, 0);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000c');
select public._t_count('T11h membro enxerga arquivos da família',
  $q$select count(*) from storage.objects where bucket_id in ('avatars','pets')$q$, 2);
do $d$ begin
  begin
    delete from storage.objects where bucket_id = 'avatars' and name like '00000000-0000-4000-8000-00000000000b/%';
  exception when others then null;  -- o Storage pode proibir DELETE por SQL: também é uma proteção
  end;
end $d$;
select public._t_count('T11i avatar de B continua existindo após tentativa de C',
  $q$select count(*) from storage.objects where bucket_id = 'avatars' and name like '00000000-0000-4000-8000-00000000000b/%'$q$, 1);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_works('T11j admin lista uso de armazenamento',
  $q$select * from public.admin_storage_usage()$q$);
select public._t_reset();
select public._t_as('00000000-0000-4000-8000-00000000000b');
select public._t_fails('T11k membro NÃO lista uso de armazenamento',
  $q$select * from public.admin_storage_usage()$q$);
select public._t_reset();

-- ======================= T12 — Código da família =======================
-- D erra o código 5 vezes: na 6ª tentativa é bloqueado, mesmo com o código certo
select public._t_as('00000000-0000-4000-8000-00000000000d');
select public._t_count('T12a código errado => invalid_code',
  $q$select count(*) from (select public.redeem_family_code('errado') as r) t where r ->> 'reason' = 'invalid_code'$q$, 1);
select public.redeem_family_code('errado2');
select public.redeem_family_code('errado3');
select public.redeem_family_code('errado4');
select public.redeem_family_code('errado5');
select public._t_count('T12b após 5 falhas, até o código CERTO é bloqueado',
  $q$select count(*) from (select public.redeem_family_code('segredo-de-teste') as r) t where r ->> 'reason' = 'too_many_attempts'$q$, 1);
select public._t_count('T12c D continua sem ser membro',
  $q$select count(*) from public.posts$q$, 0);
select public._t_reset();

-- E acerta o código (com espaços e maiúsculas: a normalização aceita)
select public._t_as('00000000-0000-4000-8000-00000000000e');
select public._t_count('T12d código certo => joined',
  $q$select count(*) from (select public.redeem_family_code('  SEGREDO-de-teste ') as r) t where r ->> 'reason' = 'joined'$q$, 1);
select public._t_count('T12e E agora enxerga os posts',
  $q$select count(*) from public.posts$q$, 2);
select public._t_reset();

-- Remoção e último admin
select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_fails('T12f NÃO é possível rebaixar o último admin',
  $q$select public.admin_set_member_role('00000000-0000-4000-8000-00000000000a', 'member')$q$);
select public._t_fails('T12g NÃO é possível remover o último admin',
  $q$select public.admin_remove_member('00000000-0000-4000-8000-00000000000a')$q$);
select public._t_works('T12h admin remove E',
  $q$select public.admin_remove_member('00000000-0000-4000-8000-00000000000e')$q$);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000e');
select public._t_count('T12i E removido NÃO vê mais posts', $q$select count(*) from public.posts$q$, 0);
select public._t_count('T12j E removido NÃO consegue voltar com o código',
  $q$select count(*) from (select public.redeem_family_code('segredo-de-teste') as r) t where r ->> 'reason' = 'removed'$q$, 1);
select public._t_reset();

select public._t_as('00000000-0000-4000-8000-00000000000a');
select public._t_works('T12k admin promove B a admin',
  $q$select public.admin_set_member_role('00000000-0000-4000-8000-00000000000b', 'admin')$q$);
select public._t_works('T12l agora A pode ser rebaixado (existe outro admin)',
  $q$select public.admin_set_member_role('00000000-0000-4000-8000-00000000000a', 'member')$q$);
select public._t_reset();

-- ======================= Resultado =======================
select public._t_log('FIM DOS TESTES', true);

-- O Supabase SQL Editor mostra apenas o resultado da ÚLTIMA instrução. Para ver
-- o relatório E desfazer tudo, terminamos com um erro proposital: a transação
-- é abortada (nada é gravado) e a mensagem do erro contém o relatório.
do $d$
begin
  raise exception E'\n=== RESULTADO DOS TESTES (este erro é proposital; nada foi gravado) ===\n%',
    current_setting('t.results');
end $d$;

rollback;  -- só é alcançado se o editor continuar após o erro

-- ======================= LIMPEZA (só se algo ficou para trás) =======================
-- delete from auth.users where email like '%@teste.invalid';

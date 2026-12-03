-- =====================================================================
-- 0004_movies.sql
-- Filme do fim de semana: rodadas, sugestões, votos, galeria de
-- assistidos, avaliações e as funções de encerramento.
-- Depende de: 0001_core.sql
--
-- Decisões assumidas (ver docs/PROJECT_STATUS.md):
--  * Cada pessoa tem UM voto por rodada; pode TROCAR o voto enquanto a
--    rodada estiver aberta (continua sendo uma única linha).
--  * Pode votar no próprio filme.
--  * Empate: a rodada vira 'tied', uma NOVA rodada abre normalmente e o
--    admin resolve o empate quando quiser (admin_resolve_tie).
--  * Rodada sem nenhum voto: encerra sem vencedor ('no_votes').
-- =====================================================================

create table if not exists public.movie_rounds (
  id                    uuid primary key default gen_random_uuid(),
  status                text not null default 'open' check (status in ('open', 'closed', 'tied')),
  opens_at              timestamptz not null default now(),
  closes_at             timestamptz not null,
  closed_at             timestamptz,
  closed_by             uuid references public.profiles (id) on delete set null, -- nulo = automático
  winner_suggestion_id  uuid,            -- FK adicionada após movie_suggestions
  tie_resolved_by       uuid references public.profiles (id) on delete set null,
  created_at            timestamptz not null default now(),
  check ((status = 'open') = (closed_at is null)),
  check (closes_at > opens_at)
);

-- Garante, no banco, que só existe UMA rodada aberta por vez.
create unique index if not exists movie_rounds_single_open
  on public.movie_rounds ((status)) where status = 'open';

create index if not exists movie_rounds_closed_idx on public.movie_rounds (closed_at desc);

create table if not exists public.movie_suggestions (
  id                  uuid primary key default gen_random_uuid(),
  round_id            uuid not null references public.movie_rounds (id) on delete cascade,
  suggested_by        uuid references public.profiles (id) on delete set null default auth.uid(),
  tmdb_id             integer check (tmdb_id is null or tmdb_id > 0),  -- nulo = cadastro manual
  title               text not null check (char_length(btrim(title)) between 1 and 200),
  release_year        smallint check (release_year is null or release_year between 1880 and 2100),
  genres              text[] not null default '{}' check (cardinality(genres) <= 10),
  overview            text check (overview is null or char_length(overview) <= 2000),
  tmdb_rating         numeric(3,1) check (tmdb_rating is null or tmdb_rating between 0 and 10),
  poster_path         text check (poster_path is null or poster_path ~ '^/[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$'),
  custom_poster_path  text check (custom_poster_path is null or char_length(custom_poster_path) <= 300),
  platform            text check (platform is null or char_length(platform) <= 100),
  link                text check (link is null or (link ~* '^https?://' and char_length(link) <= 500)),
  note                text check (note is null or char_length(note) <= 500),
  created_at          timestamptz not null default now(),
  unique (round_id, id),            -- usada pela chave composta de movie_votes
  unique (round_id, suggested_by),  -- uma sugestão por pessoa por rodada
  unique (round_id, tmdb_id)        -- o mesmo filme não entra duas vezes na rodada
);

alter table public.movie_rounds
  drop constraint if exists movie_rounds_winner_fk;
alter table public.movie_rounds
  add constraint movie_rounds_winner_fk
  foreign key (winner_suggestion_id) references public.movie_suggestions (id) on delete set null;

create index if not exists movie_suggestions_round_idx on public.movie_suggestions (round_id);

-- PK (round_id, user_id) => um voto por rodada. A chave composta garante que
-- a sugestão votada pertence à MESMA rodada.
create table if not exists public.movie_votes (
  round_id       uuid not null,
  user_id        uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  suggestion_id  uuid not null,
  created_at     timestamptz not null default now(),
  primary key (round_id, user_id),
  foreign key (round_id, suggestion_id)
    references public.movie_suggestions (round_id, id) on delete cascade
);

create index if not exists movie_votes_suggestion_idx on public.movie_votes (suggestion_id);

-- Galeria de assistidos (cópia dos dados: preserva o histórico mesmo que
-- a sugestão seja removida).
create table if not exists public.watched_movies (
  id                  uuid primary key default gen_random_uuid(),
  round_id            uuid unique references public.movie_rounds (id) on delete set null,
  tmdb_id             integer,
  title               text not null,
  release_year        smallint,
  genres              text[] not null default '{}',
  overview            text,
  tmdb_rating         numeric(3,1),
  poster_path         text,
  custom_poster_path  text,
  platform            text,
  suggested_by        uuid references public.profiles (id) on delete set null,
  watched_on          date not null,
  created_at          timestamptz not null default now()
);

create index if not exists watched_movies_date_idx on public.watched_movies (watched_on desc);

create table if not exists public.movie_ratings (
  watched_movie_id  uuid not null references public.watched_movies (id) on delete cascade,
  user_id           uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  rating            smallint not null check (rating between 1 and 5),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  primary key (watched_movie_id, user_id)
);

drop trigger if exists movie_ratings_updated_at on public.movie_ratings;
create trigger movie_ratings_updated_at
  before update on public.movie_ratings
  for each row execute function public.set_updated_at();

-- Média e quantidade de avaliações (respeita a RLS de quem consulta).
create or replace view public.watched_movies_with_stats
with (security_invoker = true) as
select w.*,
       round(avg(r.rating)::numeric, 2) as rating_avg,
       count(r.rating)                   as rating_count
  from public.watched_movies w
  left join public.movie_ratings r on r.watched_movie_id = w.id
 group by w.id;

-- ---------------------------------------------------------------------
-- Funções internas (não chamáveis pelo navegador)
-- ---------------------------------------------------------------------

-- Próximo fechamento: configurado em family_settings (padrão: sábado 15:00,
-- fuso America/Sao_Paulo), sempre no futuro.
create or replace function public.next_round_close_at()
returns timestamptz
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_tz        text;
  v_dow       int;
  v_time      time;
  v_local     timestamp;
  v_candidate timestamp;
begin
  select s.timezone, s.movie_close_weekday, s.movie_close_time
    into v_tz, v_dow, v_time
    from public.family_settings s where s.id = true;

  v_local := now() at time zone v_tz;
  v_candidate := date_trunc('day', v_local)
                 + (((v_dow - extract(dow from v_local)::int + 7) % 7) * interval '1 day')
                 + v_time;
  if v_candidate <= v_local then
    v_candidate := v_candidate + interval '7 days';
  end if;
  return v_candidate at time zone v_tz;
end;
$$;

-- Contagem de votos por sugestão de uma rodada.
create or replace function public._round_tally(p_round_id uuid)
returns table (suggestion_id uuid, votes bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, count(v.user_id)
    from public.movie_suggestions s
    left join public.movie_votes v
           on v.suggestion_id = s.id and v.round_id = s.round_id
   where s.round_id = p_round_id
   group by s.id;
$$;

-- Copia a sugestão vencedora para a galeria de assistidos.
create or replace function public._record_watched(p_round_id uuid, p_suggestion_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tz  text;
  v_id  uuid;
begin
  select s.timezone into v_tz from public.family_settings s where s.id = true;

  insert into public.watched_movies (
    round_id, tmdb_id, title, release_year, genres, overview, tmdb_rating,
    poster_path, custom_poster_path, platform, suggested_by, watched_on
  )
  select p_round_id, m.tmdb_id, m.title, m.release_year, m.genres, m.overview, m.tmdb_rating,
         m.poster_path, m.custom_poster_path, m.platform, m.suggested_by,
         (now() at time zone v_tz)::date
    from public.movie_suggestions m
   where m.id = p_suggestion_id and m.round_id = p_round_id
  returning id into v_id;

  if v_id is null then
    raise exception 'suggestion_not_in_round' using errcode = '23503';
  end if;
  return v_id;
end;
$$;

-- Núcleo do encerramento. Tudo em uma transação: ou conclui tudo
-- (resultado + galeria + nova rodada) ou nada é alterado.
create or replace function public._close_round(p_round_id uuid, p_closed_by uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_round      public.movie_rounds%rowtype;
  v_max        bigint;
  v_top        uuid[];
  v_winner     uuid;
  v_result     text;
  v_new_round  uuid;
begin
  -- Trava a linha: dois encerramentos simultâneos não se atropelam.
  select * into v_round from public.movie_rounds r where r.id = p_round_id for update;
  if not found then
    raise exception 'round_not_found' using errcode = 'P0002';
  end if;
  if v_round.status <> 'open' then
    return jsonb_build_object('result', 'already_closed');
  end if;

  select coalesce(max(t.votes), 0) into v_max from public._round_tally(p_round_id) t;
  select coalesce(array_agg(t.suggestion_id), '{}'::uuid[]) into v_top
    from public._round_tally(p_round_id) t where t.votes = v_max;

  if v_max = 0 then
    update public.movie_rounds
       set status = 'closed', closed_at = now(), closed_by = p_closed_by
     where id = p_round_id;
    v_result := 'no_votes';

  elsif cardinality(v_top) > 1 then
    update public.movie_rounds
       set status = 'tied', closed_at = now(), closed_by = p_closed_by
     where id = p_round_id;
    v_result := 'tied';

  else
    v_winner := v_top[1];
    perform public._record_watched(p_round_id, v_winner);
    update public.movie_rounds
       set status = 'closed', closed_at = now(), closed_by = p_closed_by,
           winner_suggestion_id = v_winner
     where id = p_round_id;
    v_result := 'winner';
  end if;

  insert into public.movie_rounds (status, closes_at)
  values ('open', public.next_round_close_at())
  returning id into v_new_round;

  return jsonb_build_object(
    'result', v_result, 'round_id', p_round_id,
    'winner_suggestion_id', v_winner, 'new_round_id', v_new_round
  );
end;
$$;

-- Chamada pelo agendador (pg_cron, ver 0008): fecha rodadas vencidas.
-- Idempotente: se rodar duas vezes, a segunda não encontra nada.
create or replace function public.auto_close_due_rounds()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_round record;
  v_count integer := 0;
begin
  for v_round in
    select r.id from public.movie_rounds r
     where r.status = 'open' and r.closes_at <= now()
     order by r.closes_at
  loop
    perform public._close_round(v_round.id, null);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------
-- Funções de administrador
-- ---------------------------------------------------------------------
create or replace function public.admin_close_round(p_round_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_round_id uuid := p_round_id;
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if v_round_id is null then
    select r.id into v_round_id from public.movie_rounds r where r.status = 'open';
  end if;
  if v_round_id is null then
    raise exception 'round_not_found' using errcode = 'P0002';
  end if;
  return public._close_round(v_round_id, (select auth.uid()));
end;
$$;

create or replace function public.admin_resolve_tie(p_round_id uuid, p_suggestion_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_max    bigint;
  v_top    uuid[];
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  select r.status into v_status from public.movie_rounds r where r.id = p_round_id for update;
  if not found then
    raise exception 'round_not_found' using errcode = 'P0002';
  end if;
  if v_status <> 'tied' then
    raise exception 'round_not_tied' using errcode = '23514';
  end if;

  select coalesce(max(t.votes), 0) into v_max from public._round_tally(p_round_id) t;
  select coalesce(array_agg(t.suggestion_id), '{}'::uuid[]) into v_top
    from public._round_tally(p_round_id) t where t.votes = v_max;

  if not (p_suggestion_id = any (v_top)) then
    raise exception 'suggestion_not_tied' using errcode = '23514';
  end if;

  perform public._record_watched(p_round_id, p_suggestion_id);
  update public.movie_rounds
     set status = 'closed', winner_suggestion_id = p_suggestion_id,
         tie_resolved_by = (select auth.uid())
   where id = p_round_id;

  return jsonb_build_object('result', 'tie_resolved', 'round_id', p_round_id,
                            'winner_suggestion_id', p_suggestion_id);
end;
$$;

-- Reagendar o fechamento da rodada aberta (ex.: viagem, feriado).
create or replace function public.admin_set_round_close(p_round_id uuid, p_closes_at timestamptz)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_closes_at <= now() then
    raise exception 'closes_at_must_be_future' using errcode = '22023';
  end if;
  update public.movie_rounds set closes_at = p_closes_at
   where id = p_round_id and status = 'open';
  if not found then
    raise exception 'round_not_found' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.next_round_close_at()                    from public, anon, authenticated;
revoke all on function public._round_tally(uuid)                       from public, anon, authenticated;
revoke all on function public._record_watched(uuid, uuid)              from public, anon, authenticated;
revoke all on function public._close_round(uuid, uuid)                 from public, anon, authenticated;
revoke all on function public.auto_close_due_rounds()                  from public, anon, authenticated;
revoke all on function public.admin_close_round(uuid)                  from public, anon;
revoke all on function public.admin_resolve_tie(uuid, uuid)            from public, anon;
revoke all on function public.admin_set_round_close(uuid, timestamptz) from public, anon;
grant execute on function public.admin_close_round(uuid)                  to authenticated;
grant execute on function public.admin_resolve_tie(uuid, uuid)            to authenticated;
grant execute on function public.admin_set_round_close(uuid, timestamptz) to authenticated;

-- Primeira rodada (somente se ainda não houver uma aberta)
insert into public.movie_rounds (status, closes_at)
select 'open', public.next_round_close_at()
 where not exists (select 1 from public.movie_rounds where status = 'open');

-- ---------------------------------------------------------------------
-- RLS e permissões
-- ---------------------------------------------------------------------
alter table public.movie_rounds      enable row level security;
alter table public.movie_suggestions enable row level security;
alter table public.movie_votes       enable row level security;
alter table public.watched_movies    enable row level security;
alter table public.movie_ratings     enable row level security;

revoke all on table public.movie_rounds, public.movie_suggestions, public.movie_votes,
                    public.watched_movies, public.movie_ratings
  from anon, authenticated;
revoke all on public.watched_movies_with_stats from anon;
grant select on public.watched_movies_with_stats to authenticated;

-- rodadas: somente leitura (escrita só pelas funções acima)
grant select on public.movie_rounds to authenticated;

drop policy if exists movie_rounds_select on public.movie_rounds;
create policy movie_rounds_select on public.movie_rounds
  for select to authenticated using ((select public.is_member()));

-- sugestões: somente com a rodada ABERTA e dentro do prazo
grant select, insert, delete on public.movie_suggestions to authenticated;
grant update (platform, link, note, custom_poster_path) on public.movie_suggestions to authenticated;

drop policy if exists movie_suggestions_select on public.movie_suggestions;
create policy movie_suggestions_select on public.movie_suggestions
  for select to authenticated using ((select public.is_member()));

drop policy if exists movie_suggestions_insert on public.movie_suggestions;
create policy movie_suggestions_insert on public.movie_suggestions
  for insert to authenticated
  with check (
    (select public.is_member())
    and suggested_by = (select auth.uid())
    and (custom_poster_path is null
         or starts_with(custom_poster_path, (select auth.uid())::text || '/'))
    and exists (select 1 from public.movie_rounds r
                 where r.id = movie_suggestions.round_id
                   and r.status = 'open' and r.closes_at > now())
  );

drop policy if exists movie_suggestions_update on public.movie_suggestions;
create policy movie_suggestions_update on public.movie_suggestions
  for update to authenticated
  using (
    (select public.is_member()) and suggested_by = (select auth.uid())
    and exists (select 1 from public.movie_rounds r
                 where r.id = movie_suggestions.round_id
                   and r.status = 'open' and r.closes_at > now())
  )
  with check (
    (select public.is_member()) and suggested_by = (select auth.uid())
    and (custom_poster_path is null
         or starts_with(custom_poster_path, (select auth.uid())::text || '/'))
  );

drop policy if exists movie_suggestions_delete on public.movie_suggestions;
create policy movie_suggestions_delete on public.movie_suggestions
  for delete to authenticated
  using (
    (select public.is_member())
    and (suggested_by = (select auth.uid()) or (select public.is_admin()))
    and exists (select 1 from public.movie_rounds r
                 where r.id = movie_suggestions.round_id and r.status = 'open')
  );

-- votos: um por rodada; trocar/retirar apenas com a rodada aberta
grant select, insert, delete on public.movie_votes to authenticated;
grant update (suggestion_id) on public.movie_votes to authenticated;

drop policy if exists movie_votes_select on public.movie_votes;
create policy movie_votes_select on public.movie_votes
  for select to authenticated using ((select public.is_member()));

drop policy if exists movie_votes_insert on public.movie_votes;
create policy movie_votes_insert on public.movie_votes
  for insert to authenticated
  with check (
    (select public.is_member()) and user_id = (select auth.uid())
    and exists (select 1 from public.movie_rounds r
                 where r.id = movie_votes.round_id
                   and r.status = 'open' and r.closes_at > now())
  );

drop policy if exists movie_votes_update on public.movie_votes;
create policy movie_votes_update on public.movie_votes
  for update to authenticated
  using (
    (select public.is_member()) and user_id = (select auth.uid())
    and exists (select 1 from public.movie_rounds r
                 where r.id = movie_votes.round_id
                   and r.status = 'open' and r.closes_at > now())
  )
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists movie_votes_delete on public.movie_votes;
create policy movie_votes_delete on public.movie_votes
  for delete to authenticated
  using (
    (select public.is_member()) and user_id = (select auth.uid())
    and exists (select 1 from public.movie_rounds r
                 where r.id = movie_votes.round_id and r.status = 'open')
  );

-- assistidos: sem INSERT para o cliente (só as funções de encerramento inserem)
grant select, delete on public.watched_movies to authenticated;
grant update (watched_on) on public.watched_movies to authenticated;

drop policy if exists watched_movies_select on public.watched_movies;
create policy watched_movies_select on public.watched_movies
  for select to authenticated using ((select public.is_member()));

drop policy if exists watched_movies_update on public.watched_movies;
create policy watched_movies_update on public.watched_movies
  for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

drop policy if exists watched_movies_delete on public.watched_movies;
create policy watched_movies_delete on public.watched_movies
  for delete to authenticated using ((select public.is_admin()));

-- avaliações: cada pessoa gerencia a própria nota
grant select, insert, delete on public.movie_ratings to authenticated;
grant update (rating) on public.movie_ratings to authenticated;

drop policy if exists movie_ratings_select on public.movie_ratings;
create policy movie_ratings_select on public.movie_ratings
  for select to authenticated using ((select public.is_member()));

drop policy if exists movie_ratings_insert on public.movie_ratings;
create policy movie_ratings_insert on public.movie_ratings
  for insert to authenticated
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists movie_ratings_update on public.movie_ratings;
create policy movie_ratings_update on public.movie_ratings
  for update to authenticated
  using ((select public.is_member()) and user_id = (select auth.uid()))
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists movie_ratings_delete on public.movie_ratings;
create policy movie_ratings_delete on public.movie_ratings
  for delete to authenticated
  using ((select public.is_member()) and user_id = (select auth.uid()));

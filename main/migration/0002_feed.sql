-- =====================================================================
-- 0002_feed.sql
-- Feed social: publicações, imagens, comentários, reações, enquetes.
-- Depende de: 0001_core.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- posts (publicações comuns e enquetes)
-- ---------------------------------------------------------------------
create table if not exists public.posts (
  id              uuid primary key default gen_random_uuid(),
  author_id       uuid references public.profiles (id) on delete set null default auth.uid(),
  type            text not null default 'post' check (type in ('post', 'poll')),
  body            text check (body is null or (char_length(btrim(body)) between 1 and 5000)),
  video_url       text check (video_url is null or (video_url ~* '^https://' and char_length(video_url) <= 500)),
  video_provider  text check (video_provider is null or video_provider in ('youtube', 'instagram', 'tiktok')),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  edited_at       timestamptz,
  check ((video_url is null) = (video_provider is null)),
  check (type = 'post' or video_url is null),
  unique (id, type)  -- permite a chave estrangeira composta de polls
);

create index if not exists posts_feed_idx   on public.posts (created_at desc, id desc);
create index if not exists posts_author_idx on public.posts (author_id);

create or replace function public.posts_before_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  if new.body is distinct from old.body then
    new.edited_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists posts_before_update on public.posts;
create trigger posts_before_update
  before update on public.posts
  for each row execute function public.posts_before_update();

-- ---------------------------------------------------------------------
-- post_images (até 10 por publicação; guarda caminhos do Storage)
-- ---------------------------------------------------------------------
create table if not exists public.post_images (
  id            uuid primary key default gen_random_uuid(),
  post_id       uuid not null references public.posts (id) on delete cascade,
  storage_path  text not null check (char_length(storage_path) <= 300),
  thumb_path    text check (thumb_path is null or char_length(thumb_path) <= 300),
  width         integer check (width is null or width between 1 and 10000),
  height        integer check (height is null or height between 1 and 10000),
  position      smallint not null default 0 check (position between 0 and 9),
  created_at    timestamptz not null default now(),
  unique (post_id, position)
);

create index if not exists post_images_post_idx on public.post_images (post_id);

-- ---------------------------------------------------------------------
-- comments
-- ---------------------------------------------------------------------
create table if not exists public.comments (
  id          uuid primary key default gen_random_uuid(),
  post_id     uuid not null references public.posts (id) on delete cascade,
  author_id   uuid references public.profiles (id) on delete set null default auth.uid(),
  body        text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at  timestamptz not null default now()
);

create index if not exists comments_post_idx on public.comments (post_id, created_at);

-- ---------------------------------------------------------------------
-- reactions: PK (post_id, user_id) => no máximo UMA reação por pessoa
-- por publicação, garantido pelo banco mesmo com cliques simultâneos.
-- value: 1 = curtir, -1 = descurtir
-- ---------------------------------------------------------------------
create table if not exists public.reactions (
  post_id     uuid not null references public.posts (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  value       smallint not null check (value in (1, -1)),
  created_at  timestamptz not null default now(),
  primary key (post_id, user_id)
);

-- Alterna/substitui a reação em UMA instrução atômica:
--   mesma reação já existente  -> remove (toggle)
--   reação diferente existente -> substitui
--   nenhuma                    -> cria
-- Retorna a reação atual do usuário: 1, -1 ou 0 (nenhuma).
create or replace function public.set_reaction(p_post_id uuid, p_value smallint)
returns smallint
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid    uuid := (select auth.uid());
  v_result smallint;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;
  if p_value not in (1, -1) then
    raise exception 'invalid_reaction' using errcode = '22023';
  end if;

  with removed as (
    delete from public.reactions
     where post_id = p_post_id and user_id = v_uid and value = p_value
    returning 1
  )
  insert into public.reactions (post_id, user_id, value)
  select p_post_id, v_uid, p_value
   where not exists (select 1 from removed)
  on conflict (post_id, user_id) do update set value = excluded.value;

  select r.value into v_result
    from public.reactions r
   where r.post_id = p_post_id and r.user_id = v_uid;

  return coalesce(v_result, 0);
end;
$$;

revoke all on function public.set_reaction(uuid, smallint) from public, anon;
grant execute on function public.set_reaction(uuid, smallint) to authenticated;

-- ---------------------------------------------------------------------
-- Enquetes
-- ---------------------------------------------------------------------
create table if not exists public.polls (
  post_id    uuid primary key,
  post_type  text not null default 'poll' check (post_type = 'poll'),
  question   text not null check (char_length(btrim(question)) between 1 and 200),
  -- garante que só posts do tipo 'poll' tenham enquete
  foreign key (post_id, post_type) references public.posts (id, type) on delete cascade
);

create table if not exists public.poll_options (
  id        uuid primary key default gen_random_uuid(),
  poll_id   uuid not null references public.polls (post_id) on delete cascade,
  label     text not null check (char_length(btrim(label)) between 1 and 100),
  position  smallint not null check (position between 0 and 4),
  unique (poll_id, id),        -- usada pela chave composta de poll_votes
  unique (poll_id, position)
);

-- PK (poll_id, user_id) => um voto por enquete.
-- A chave composta (poll_id, option_id) impede votar em opção de OUTRA enquete.
create table if not exists public.poll_votes (
  poll_id     uuid not null,
  user_id     uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  option_id   uuid not null,
  created_at  timestamptz not null default now(),
  primary key (poll_id, user_id),
  foreign key (poll_id, option_id) references public.poll_options (poll_id, id) on delete cascade
);

create index if not exists poll_votes_option_idx on public.poll_votes (option_id);

-- Regra "2 a 5 alternativas", verificada ao FINAL da transação (deferida),
-- para permitir inserir enquete e opções no mesmo commit.
create or replace function public.enforce_poll_option_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_poll_id uuid;
  v_count   int;
begin
  if tg_table_name = 'polls' then
    v_poll_id := new.post_id;
  elsif tg_op = 'DELETE' then
    v_poll_id := old.poll_id;
  else
    v_poll_id := new.poll_id;
  end if;

  select count(*) into v_count from public.poll_options o where o.poll_id = v_poll_id;

  if exists (select 1 from public.polls p where p.post_id = v_poll_id)
     and (v_count < 2 or v_count > 5) then
    raise exception 'poll_requires_2_to_5_options' using errcode = '23514';
  end if;
  return null;
end;
$$;

drop trigger if exists polls_option_count on public.polls;
create constraint trigger polls_option_count
  after insert on public.polls
  deferrable initially deferred
  for each row execute function public.enforce_poll_option_count();

drop trigger if exists poll_options_option_count on public.poll_options;
create constraint trigger poll_options_option_count
  after insert or delete on public.poll_options
  deferrable initially deferred
  for each row execute function public.enforce_poll_option_count();

-- Cria enquete completa (post + pergunta + opções) em uma transação.
create or replace function public.create_poll(p_question text, p_options text[])
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_post_id uuid;
  v_options text[];
begin
  if (select auth.uid()) is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  v_options := array(
    select btrim(t.o) from unnest(p_options) with ordinality as t(o, ord)
     where btrim(t.o) <> '' order by t.ord
  );

  if cardinality(v_options) not between 2 and 5 then
    raise exception 'poll_requires_2_to_5_options' using errcode = '23514';
  end if;

  insert into public.posts (type) values ('poll') returning id into v_post_id;
  insert into public.polls (post_id, question) values (v_post_id, btrim(p_question));
  insert into public.poll_options (poll_id, label, position)
  select v_post_id, t.o, (t.ord - 1)::smallint
    from unnest(v_options) with ordinality as t(o, ord);

  return v_post_id;
end;
$$;

revoke all on function public.create_poll(text, text[]) from public, anon;
grant execute on function public.create_poll(text, text[]) to authenticated;

-- ---------------------------------------------------------------------
-- get_feed: devolve o feed completo em UMA requisição (evita N+1).
-- Paginação por cursor: passe created_at e id do último item recebido.
-- p_post_id: busca um único post (útil para atualizar um card via Realtime).
-- ---------------------------------------------------------------------
create or replace function public.get_feed(
  p_limit             int default 20,
  p_cursor_created_at timestamptz default null,
  p_cursor_id         uuid default null,
  p_post_id           uuid default null
)
returns table (
  id uuid, type text, body text, video_url text, video_provider text,
  created_at timestamptz, updated_at timestamptz, edited_at timestamptz,
  author_id uuid, author_name text, author_nickname text,
  author_avatar_path text, author_is_former boolean,
  images jsonb, poll jsonb,
  likes bigint, dislikes bigint, comments_count bigint, my_reaction smallint
)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    p.id, p.type, p.body, p.video_url, p.video_provider,
    p.created_at, p.updated_at, p.edited_at,
    p.author_id, pr.full_name, pr.nickname, pr.avatar_path,
    (fm.status is distinct from 'active'),
    coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', i.id, 'path', i.storage_path, 'thumb_path', i.thumb_path,
               'width', i.width, 'height', i.height) order by i.position)
        from public.post_images i where i.post_id = p.id
    ), '[]'::jsonb),
    case when p.type = 'poll' then (
      select jsonb_build_object(
        'question', pl.question,
        'total_votes', (select count(*) from public.poll_votes v where v.poll_id = pl.post_id),
        'my_vote', (select v.option_id from public.poll_votes v
                     where v.poll_id = pl.post_id and v.user_id = (select auth.uid())),
        'options', (
          select jsonb_agg(jsonb_build_object(
                   'id', o.id, 'label', o.label, 'position', o.position,
                   'votes', (select count(*) from public.poll_votes v2 where v2.option_id = o.id)
                 ) order by o.position)
            from public.poll_options o where o.poll_id = pl.post_id
        )
      )
      from public.polls pl where pl.post_id = p.id
    ) end,
    (select count(*) from public.reactions r where r.post_id = p.id and r.value = 1),
    (select count(*) from public.reactions r where r.post_id = p.id and r.value = -1),
    (select count(*) from public.comments c where c.post_id = p.id),
    coalesce((select r.value from public.reactions r
               where r.post_id = p.id and r.user_id = (select auth.uid())), 0)::smallint
  from public.posts p
  left join public.profiles pr on pr.id = p.author_id
  left join public.family_members fm on fm.user_id = p.author_id
  where (p_post_id is null or p.id = p_post_id)
    and (p_cursor_created_at is null or (p.created_at, p.id) < (p_cursor_created_at, p_cursor_id))
  order by p.created_at desc, p.id desc
  limit least(greatest(p_limit, 1), 50);
$$;

revoke all on function public.get_feed(int, timestamptz, uuid, uuid) from public, anon;
grant execute on function public.get_feed(int, timestamptz, uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------
-- RLS e permissões
-- ---------------------------------------------------------------------
alter table public.posts        enable row level security;
alter table public.post_images  enable row level security;
alter table public.comments     enable row level security;
alter table public.reactions    enable row level security;
alter table public.polls        enable row level security;
alter table public.poll_options enable row level security;
alter table public.poll_votes   enable row level security;

revoke all on table public.posts, public.post_images, public.comments, public.reactions,
                    public.polls, public.poll_options, public.poll_votes
  from anon, authenticated;

-- posts: edição só do texto (body), apenas pelo autor. Exclusão: autor ou admin.
grant select, insert, delete on public.posts to authenticated;
grant update (body) on public.posts to authenticated;

drop policy if exists posts_select on public.posts;
create policy posts_select on public.posts
  for select to authenticated using ((select public.is_member()));

drop policy if exists posts_insert on public.posts;
create policy posts_insert on public.posts
  for insert to authenticated
  with check ((select public.is_member()) and author_id = (select auth.uid()));

drop policy if exists posts_update on public.posts;
create policy posts_update on public.posts
  for update to authenticated
  using ((select public.is_member()) and author_id = (select auth.uid()))
  with check ((select public.is_member()) and author_id = (select auth.uid()));

drop policy if exists posts_delete on public.posts;
create policy posts_delete on public.posts
  for delete to authenticated
  using ((select public.is_member())
         and (author_id = (select auth.uid()) or (select public.is_admin())));

-- post_images: só o autor do post, e só com caminhos dentro da própria pasta
grant select, insert, delete on public.post_images to authenticated;

drop policy if exists post_images_select on public.post_images;
create policy post_images_select on public.post_images
  for select to authenticated using ((select public.is_member()));

drop policy if exists post_images_insert on public.post_images;
create policy post_images_insert on public.post_images
  for insert to authenticated
  with check (
    (select public.is_member())
    and exists (select 1 from public.posts p
                 where p.id = post_images.post_id and p.author_id = (select auth.uid()))
    and starts_with(storage_path, (select auth.uid())::text || '/')
    and (thumb_path is null or starts_with(thumb_path, (select auth.uid())::text || '/'))
  );

drop policy if exists post_images_delete on public.post_images;
create policy post_images_delete on public.post_images
  for delete to authenticated
  using (
    (select public.is_member())
    and (
      (select public.is_admin())
      or exists (select 1 from public.posts p
                  where p.id = post_images.post_id and p.author_id = (select auth.uid()))
    )
  );

-- comments
grant select, insert, delete on public.comments to authenticated;

drop policy if exists comments_select on public.comments;
create policy comments_select on public.comments
  for select to authenticated using ((select public.is_member()));

drop policy if exists comments_insert on public.comments;
create policy comments_insert on public.comments
  for insert to authenticated
  with check ((select public.is_member()) and author_id = (select auth.uid()));

drop policy if exists comments_delete on public.comments;
create policy comments_delete on public.comments
  for delete to authenticated
  using ((select public.is_member())
         and (author_id = (select auth.uid()) or (select public.is_admin())));

-- reactions
grant select, insert, delete on public.reactions to authenticated;
grant update (value) on public.reactions to authenticated;

drop policy if exists reactions_select on public.reactions;
create policy reactions_select on public.reactions
  for select to authenticated using ((select public.is_member()));

drop policy if exists reactions_insert on public.reactions;
create policy reactions_insert on public.reactions
  for insert to authenticated
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists reactions_update on public.reactions;
create policy reactions_update on public.reactions
  for update to authenticated
  using ((select public.is_member()) and user_id = (select auth.uid()))
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists reactions_delete on public.reactions;
create policy reactions_delete on public.reactions
  for delete to authenticated
  using ((select public.is_member()) and user_id = (select auth.uid()));

-- polls e opções: criadas pelo autor do post; imutáveis depois
grant select, insert on public.polls        to authenticated;
grant select, insert on public.poll_options to authenticated;

drop policy if exists polls_select on public.polls;
create policy polls_select on public.polls
  for select to authenticated using ((select public.is_member()));

drop policy if exists polls_insert on public.polls;
create policy polls_insert on public.polls
  for insert to authenticated
  with check (
    (select public.is_member())
    and exists (select 1 from public.posts p
                 where p.id = polls.post_id and p.author_id = (select auth.uid()))
  );

drop policy if exists poll_options_select on public.poll_options;
create policy poll_options_select on public.poll_options
  for select to authenticated using ((select public.is_member()));

drop policy if exists poll_options_insert on public.poll_options;
create policy poll_options_insert on public.poll_options
  for insert to authenticated
  with check (
    (select public.is_member())
    and exists (select 1 from public.posts p
                 where p.id = poll_options.poll_id and p.author_id = (select auth.uid()))
  );

-- poll_votes: votos públicos entre membros; um voto por enquete; sem alterar/remover
grant select, insert on public.poll_votes to authenticated;

drop policy if exists poll_votes_select on public.poll_votes;
create policy poll_votes_select on public.poll_votes
  for select to authenticated using ((select public.is_member()));

drop policy if exists poll_votes_insert on public.poll_votes;
create policy poll_votes_insert on public.poll_votes
  for insert to authenticated
  with check ((select public.is_member()) and user_id = (select auth.uid()));

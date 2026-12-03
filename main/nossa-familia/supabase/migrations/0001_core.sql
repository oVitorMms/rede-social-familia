-- =====================================================================
-- 0001_core.sql
-- Núcleo do sistema: configurações da família, perfis, membros, papéis
-- (member/admin) e o resgate do código secreto da família.
--
-- Como executar: Supabase > SQL Editor > New query > cole tudo > Run.
-- É seguro executar mais de uma vez (idempotente), exceto o que está
-- marcado como "uma vez".
-- =====================================================================

-- pgcrypto fornece crypt()/gen_salt() para guardar o código da família
-- como hash (nunca em texto puro).
create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------
-- Função utilitária: mantém updated_at atualizado automaticamente
-- ---------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- family_settings: UMA única linha (id sempre = true)
-- ---------------------------------------------------------------------
create table if not exists public.family_settings (
  id                   boolean primary key default true check (id),
  family_name          text not null default 'Nossa Família'
                         check (char_length(btrim(family_name)) between 1 and 60),
  timezone             text not null default 'America/Sao_Paulo',
  movie_close_weekday  smallint not null default 6
                         check (movie_close_weekday between 0 and 6), -- 0=domingo ... 6=sábado
  movie_close_time     time not null default '15:00',
  access_code_hash     text,   -- hash bcrypt do código; NUNCA exposto ao cliente
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);

insert into public.family_settings (id) values (true) on conflict (id) do nothing;

-- Valida o fuso horário: um nome inválido faz esta expressão falhar.
create or replace function public.validate_family_settings()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform now() at time zone new.timezone;
  return new;
end;
$$;

drop trigger if exists family_settings_validate on public.family_settings;
create trigger family_settings_validate
  before insert or update on public.family_settings
  for each row execute function public.validate_family_settings();

drop trigger if exists family_settings_updated_at on public.family_settings;
create trigger family_settings_updated_at
  before update on public.family_settings
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- profiles: dados pessoais. A linha é criada automaticamente (trigger)
-- quando alguém se cadastra no Supabase Auth.
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  full_name    text not null check (char_length(btrim(full_name)) between 1 and 80),
  nickname     text check (nickname is null or char_length(nickname) <= 40),
  avatar_path  text check (avatar_path is null or starts_with(avatar_path, id::text || '/')),
  birth_date   date check (birth_date is null or birth_date between date '1900-01-01' and current_date),
  shirt_size   text check (shirt_size is null or char_length(shirt_size) <= 10),
  pants_size   text check (pants_size is null or char_length(pants_size) <= 10),
  shoe_size    numeric(3,1) check (shoe_size is null or shoe_size between 15 and 55),
  bio          text check (bio is null or char_length(bio) <= 500),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- family_members: QUEM pertence à família e com qual papel.
-- O papel fica aqui (e não em profiles) porque profiles é editável pelo
-- próprio usuário; esta tabela NÃO tem política de escrita para o cliente.
-- Remover alguém = status 'removed' (o conteúdo da pessoa permanece
-- atribuído a ela, como "ex-membro").
-- ---------------------------------------------------------------------
create table if not exists public.family_members (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  role        text not null default 'member' check (role in ('member', 'admin')),
  status      text not null default 'active' check (status in ('active', 'removed')),
  joined_at   timestamptz not null default now(),
  removed_at  timestamptz,
  removed_by  uuid references auth.users (id) on delete set null,
  check ((status = 'removed') = (removed_at is not null))
);

create index if not exists family_members_status_idx on public.family_members (status, role);

-- ---------------------------------------------------------------------
-- access_attempts: tentativas de código (proteção contra força bruta)
-- ---------------------------------------------------------------------
create table if not exists public.access_attempts (
  id            bigint generated always as identity primary key,
  user_id       uuid not null references auth.users (id) on delete cascade,
  success       boolean not null,
  attempted_at  timestamptz not null default now()
);

create index if not exists access_attempts_user_idx on public.access_attempts (user_id, attempted_at desc);
create index if not exists access_attempts_time_idx on public.access_attempts (attempted_at desc);

-- ---------------------------------------------------------------------
-- Funções de autorização usadas por TODAS as políticas RLS.
-- SECURITY DEFINER: leem family_members ignorando a RLS (evita recursão).
-- search_path vazio: impede sequestro de funções/tabelas homônimas.
-- ---------------------------------------------------------------------
create or replace function public.is_member()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.family_members fm
    where fm.user_id = (select auth.uid()) and fm.status = 'active'
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.family_members fm
    where fm.user_id = (select auth.uid()) and fm.status = 'active' and fm.role = 'admin'
  );
$$;

revoke all on function public.is_member() from public, anon;
revoke all on function public.is_admin()  from public, anon;
grant execute on function public.is_member() to authenticated;
grant execute on function public.is_admin()  to authenticated;

-- ---------------------------------------------------------------------
-- Cria o perfil automaticamente quando um usuário se cadastra
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    left(
      coalesce(
        nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''),
        nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
        'Sem nome'
      ),
      80
    )
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Perfis para usuários que já existiam antes desta migração
insert into public.profiles (id, full_name)
select u.id,
       left(coalesce(nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''),
                     nullif(split_part(coalesce(u.email, ''), '@', 1), ''),
                     'Sem nome'), 80)
from auth.users u
on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- Resgate do código secreto da família (abordagem B do planejamento).
-- A pessoa se cadastra no Auth normalmente, mas NÃO acessa nenhum dado
-- até resgatar o código. A comparação é feita aqui, no servidor.
--
-- IMPORTANTE: em caso de falha NÃO usamos "raise exception", porque isso
-- desfaria o registro da tentativa e anularia o limite de tentativas.
-- Por isso a função devolve jsonb {ok, reason, ...}.
-- ---------------------------------------------------------------------
create or replace function public.redeem_family_code(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_max_user_failures   constant int      := 5;
  c_max_global_failures constant int      := 20;
  c_window              constant interval := interval '15 minutes';
  v_uid       uuid := (select auth.uid());
  v_status    text;
  v_hash      text;
  v_user_fail int;
  v_glob_fail int;
  v_ok        boolean;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '28000';
  end if;

  -- Serializa tentativas do mesmo usuário (evita contornar o limite com
  -- requisições simultâneas).
  perform pg_advisory_xact_lock(hashtextextended('redeem:' || v_uid::text, 0));

  select fm.status into v_status from public.family_members fm where fm.user_id = v_uid;
  if v_status = 'active' then
    return jsonb_build_object('ok', true, 'reason', 'already_member');
  elsif v_status = 'removed' then
    return jsonb_build_object('ok', false, 'reason', 'removed');
  end if;

  select count(*) into v_user_fail
    from public.access_attempts a
   where a.user_id = v_uid and not a.success and a.attempted_at > now() - c_window;
  select count(*) into v_glob_fail
    from public.access_attempts a
   where not a.success and a.attempted_at > now() - c_window;

  if v_user_fail >= c_max_user_failures or v_glob_fail >= c_max_global_failures then
    return jsonb_build_object('ok', false, 'reason', 'too_many_attempts', 'retry_after_minutes', 15);
  end if;

  select s.access_code_hash into v_hash from public.family_settings s where s.id = true;
  if v_hash is null then
    return jsonb_build_object('ok', false, 'reason', 'not_configured');
  end if;

  v_ok := extensions.crypt(lower(btrim(coalesce(p_code, ''))), v_hash) = v_hash;

  insert into public.access_attempts (user_id, success) values (v_uid, v_ok);
  delete from public.access_attempts where attempted_at < now() - interval '1 day';

  if not v_ok then
    return jsonb_build_object(
      'ok', false, 'reason', 'invalid_code',
      'attempts_left', greatest(c_max_user_failures - v_user_fail - 1, 0)
    );
  end if;

  insert into public.family_members (user_id, role) values (v_uid, 'member')
  on conflict (user_id) do nothing;

  return jsonb_build_object('ok', true, 'reason', 'joined');
end;
$$;

revoke all on function public.redeem_family_code(text) from public, anon;
grant execute on function public.redeem_family_code(text) to authenticated;

-- ---------------------------------------------------------------------
-- Funções administrativas (todas verificam is_admin() no servidor)
-- ---------------------------------------------------------------------
create or replace function public.admin_set_family_code(p_code text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_normalized text := lower(btrim(coalesce(p_code, '')));
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if char_length(v_normalized) < 8 then
    raise exception 'code_too_short' using errcode = '22023';
  end if;
  update public.family_settings
     set access_code_hash = extensions.crypt(v_normalized, extensions.gen_salt('bf'))
   where id = true;
end;
$$;

create or replace function public.admin_set_member_role(p_user_id uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current_role text;
  v_other_admins int;
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_role not in ('member', 'admin') then
    raise exception 'invalid_role' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('family_admin_roles', 0));

  select fm.role into v_current_role
    from public.family_members fm
   where fm.user_id = p_user_id and fm.status = 'active';
  if not found then
    raise exception 'member_not_found' using errcode = 'P0002';
  end if;

  if v_current_role = 'admin' and p_role = 'member' then
    select count(*) into v_other_admins
      from public.family_members fm
     where fm.role = 'admin' and fm.status = 'active' and fm.user_id <> p_user_id;
    if v_other_admins = 0 then
      raise exception 'last_admin' using errcode = '23514';
    end if;
  end if;

  update public.family_members set role = p_role where user_id = p_user_id;
end;
$$;

create or replace function public.admin_remove_member(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_current_role text;
  v_other_admins int;
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('family_admin_roles', 0));

  select fm.role into v_current_role
    from public.family_members fm
   where fm.user_id = p_user_id and fm.status = 'active';
  if not found then
    raise exception 'member_not_found' using errcode = 'P0002';
  end if;

  if v_current_role = 'admin' then
    select count(*) into v_other_admins
      from public.family_members fm
     where fm.role = 'admin' and fm.status = 'active' and fm.user_id <> p_user_id;
    if v_other_admins = 0 then
      raise exception 'last_admin' using errcode = '23514';
    end if;
  end if;

  update public.family_members
     set status = 'removed', role = 'member',
         removed_at = now(), removed_by = (select auth.uid())
   where user_id = p_user_id;
end;
$$;

create or replace function public.admin_reinstate_member(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  update public.family_members
     set status = 'active', removed_at = null, removed_by = null
   where user_id = p_user_id and status = 'removed';
  if not found then
    raise exception 'member_not_found' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.admin_set_family_code(text)        from public, anon;
revoke all on function public.admin_set_member_role(uuid, text)  from public, anon;
revoke all on function public.admin_remove_member(uuid)          from public, anon;
revoke all on function public.admin_reinstate_member(uuid)       from public, anon;
grant execute on function public.admin_set_family_code(text)       to authenticated;
grant execute on function public.admin_set_member_role(uuid, text) to authenticated;
grant execute on function public.admin_remove_member(uuid)         to authenticated;
grant execute on function public.admin_reinstate_member(uuid)      to authenticated;

-- ---------------------------------------------------------------------
-- Criação do PRIMEIRO administrador (uma vez, pelo SQL Editor).
-- Só funciona se ainda não existir nenhum admin ativo e NÃO pode ser
-- chamada pelo navegador (execução revogada para anon/authenticated).
-- Uso:  select public.bootstrap_first_admin('seu-email@exemplo.com');
-- ---------------------------------------------------------------------
create or replace function public.bootstrap_first_admin(p_email text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  if exists (select 1 from public.family_members where role = 'admin' and status = 'active') then
    raise exception 'Já existe um administrador ativo. Use o painel de administração.';
  end if;

  select u.id into v_user_id from auth.users u where lower(u.email) = lower(btrim(p_email));
  if v_user_id is null then
    raise exception 'Nenhum usuário com o e-mail % foi encontrado. Cadastre-se no app primeiro.', p_email;
  end if;

  insert into public.family_members (user_id, role, status)
  values (v_user_id, 'admin', 'active')
  on conflict (user_id) do update
    set role = 'admin', status = 'active', removed_at = null, removed_by = null;

  return 'Administrador criado: ' || p_email;
end;
$$;

revoke all on function public.bootstrap_first_admin(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Leitura: lista de membros com perfil (para a aba Família e o calendário)
-- SECURITY INVOKER: a RLS continua valendo.
-- ---------------------------------------------------------------------
create or replace function public.list_family_members(p_include_removed boolean default false)
returns table (
  user_id uuid, full_name text, nickname text, avatar_path text,
  birth_date date, shirt_size text, pants_size text, shoe_size numeric,
  bio text, role text, status text, joined_at timestamptz
)
language sql
stable
security invoker
set search_path = ''
as $$
  select fm.user_id, pr.full_name, pr.nickname, pr.avatar_path,
         pr.birth_date, pr.shirt_size, pr.pants_size, pr.shoe_size,
         pr.bio, fm.role, fm.status, fm.joined_at
    from public.family_members fm
    join public.profiles pr on pr.id = fm.user_id
   where fm.status = 'active'
      or (p_include_removed and (select public.is_admin()))
   order by lower(coalesce(nullif(pr.nickname, ''), pr.full_name));
$$;

revoke all on function public.list_family_members(boolean) from public, anon;
grant execute on function public.list_family_members(boolean) to authenticated;

-- Nome da família para a tela de login (antes de autenticar). Inofensivo.
create or replace function public.public_family_name()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select s.family_name from public.family_settings s where s.id = true;
$$;

revoke all on function public.public_family_name() from public;
grant execute on function public.public_family_name() to anon, authenticated;

-- ---------------------------------------------------------------------
-- RLS e permissões
-- ---------------------------------------------------------------------
alter table public.family_settings enable row level security;
alter table public.profiles        enable row level security;
alter table public.family_members  enable row level security;
alter table public.access_attempts enable row level security;

revoke all on table public.family_settings from anon, authenticated;
revoke all on table public.profiles        from anon, authenticated;
revoke all on table public.family_members  from anon, authenticated;
revoke all on table public.access_attempts from anon, authenticated;

-- family_settings: o hash do código NÃO está entre as colunas liberadas.
-- No JS, selecione colunas explicitamente (select * falha de propósito).
grant select (id, family_name, timezone, movie_close_weekday, movie_close_time, updated_at)
  on public.family_settings to authenticated;
grant update (family_name, timezone, movie_close_weekday, movie_close_time)
  on public.family_settings to authenticated;

drop policy if exists family_settings_select on public.family_settings;
create policy family_settings_select on public.family_settings
  for select to authenticated using ((select public.is_member()));

drop policy if exists family_settings_update on public.family_settings;
create policy family_settings_update on public.family_settings
  for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

-- profiles: o usuário vê o próprio perfil; membros veem perfis de quem
-- é/foi membro (necessário para atribuir autoria a ex-membros).
grant select on public.profiles to authenticated;
grant update (full_name, nickname, avatar_path, birth_date, shirt_size, pants_size, shoe_size, bio)
  on public.profiles to authenticated;

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select to authenticated
  using (
    id = (select auth.uid())
    or (
      (select public.is_member())
      and exists (select 1 from public.family_members fm where fm.user_id = profiles.id)
    )
  );

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()) and (select public.is_member()))
  with check (id = (select auth.uid()) and (select public.is_member()));

-- family_members: leitura apenas. Escrita SOMENTE via funções admin_*.
grant select on public.family_members to authenticated;

drop policy if exists family_members_select on public.family_members;
create policy family_members_select on public.family_members
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_member()));

-- access_attempts: RLS ligada e nenhuma política = inacessível ao cliente.

-- =====================================================================
-- 0005_pets_professionals.sql
-- Pets da família e guia de profissionais recomendados.
-- Depende de: 0001_core.sql
--
-- Permissões assumidas (ver docs/PROJECT_STATUS.md):
--  * Pets: qualquer membro cadastra e EDITA (é um perfil coletivo);
--    exclui quem cadastrou ou um admin.
--  * Profissionais: qualquer membro cadastra; edita/exclui quem
--    cadastrou ou um admin.
-- =====================================================================

create table if not exists public.pets (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(btrim(name)) between 1 and 60),
  species      text not null check (char_length(btrim(species)) between 1 and 40),
  breed        text check (breed is null or char_length(breed) <= 60),
  birth_date   date check (birth_date is null or birth_date between date '1990-01-01' and current_date),
  description  text check (description is null or char_length(description) <= 1000),
  curiosities  text check (curiosities is null or char_length(curiosities) <= 1000),
  quirks       text check (quirks is null or char_length(quirks) <= 1000),
  photo_path   text check (photo_path is null or starts_with(photo_path, id::text || '/')),
  created_by   uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

drop trigger if exists pets_updated_at on public.pets;
create trigger pets_updated_at
  before update on public.pets
  for each row execute function public.set_updated_at();

create table if not exists public.professionals (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(btrim(name)) between 1 and 100),
  category     text not null default 'outros'
                 check (category in ('eletricista', 'encanador', 'mecanico',
                                     'pedreiro', 'medico', 'outros')),
  phone        text not null check (phone ~ '^[0-9+()\s.-]{6,25}$'),
  description  text check (description is null or char_length(description) <= 1000),
  notes        text check (notes is null or char_length(notes) <= 1000),
  created_by   uuid references public.profiles (id) on delete set null default auth.uid(), -- "quem recomendou"
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index if not exists professionals_category_idx on public.professionals (category, name);

drop trigger if exists professionals_updated_at on public.professionals;
create trigger professionals_updated_at
  before update on public.professionals
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- RLS e permissões
-- ---------------------------------------------------------------------
alter table public.pets          enable row level security;
alter table public.professionals enable row level security;

revoke all on table public.pets, public.professionals from anon, authenticated;

grant select, insert, delete on public.pets to authenticated;
grant update (name, species, breed, birth_date, description, curiosities, quirks, photo_path)
  on public.pets to authenticated;

drop policy if exists pets_select on public.pets;
create policy pets_select on public.pets
  for select to authenticated using ((select public.is_member()));

drop policy if exists pets_insert on public.pets;
create policy pets_insert on public.pets
  for insert to authenticated
  with check ((select public.is_member()) and created_by = (select auth.uid()));

drop policy if exists pets_update on public.pets;
create policy pets_update on public.pets
  for update to authenticated
  using ((select public.is_member())) with check ((select public.is_member()));

drop policy if exists pets_delete on public.pets;
create policy pets_delete on public.pets
  for delete to authenticated
  using ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())));

grant select, insert, delete on public.professionals to authenticated;
grant update (name, category, phone, description, notes) on public.professionals to authenticated;

drop policy if exists professionals_select on public.professionals;
create policy professionals_select on public.professionals
  for select to authenticated using ((select public.is_member()));

drop policy if exists professionals_insert on public.professionals;
create policy professionals_insert on public.professionals
  for insert to authenticated
  with check ((select public.is_member()) and created_by = (select auth.uid()));

drop policy if exists professionals_update on public.professionals;
create policy professionals_update on public.professionals
  for update to authenticated
  using ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())))
  with check ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())));

drop policy if exists professionals_delete on public.professionals;
create policy professionals_delete on public.professionals
  for delete to authenticated
  using ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())));

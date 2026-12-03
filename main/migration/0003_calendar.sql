-- =====================================================================
-- 0003_calendar.sql
-- Calendário: eventos, confirmação de presença e lista colaborativa.
-- Aniversários NÃO são gravados aqui: são derivados de profiles.birth_date.
-- Depende de: 0001_core.sql
-- =====================================================================

create table if not exists public.events (
  id           uuid primary key default gen_random_uuid(),
  title        text not null check (char_length(btrim(title)) between 1 and 120),
  description  text check (description is null or char_length(description) <= 2000),
  location     text check (location is null or char_length(location) <= 200),
  event_date   date not null,
  event_time   time,  -- opcional (evento "dia todo" quando nulo)
  category     text not null default 'outros'
                 check (category in ('churrasco', 'aniversario', 'viagem',
                                     'reuniao_familiar', 'comemoracao', 'outros')),
  created_by   uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create index if not exists events_date_idx    on public.events (event_date, event_time);
create index if not exists events_creator_idx on public.events (created_by);

drop trigger if exists events_updated_at on public.events;
create trigger events_updated_at
  before update on public.events
  for each row execute function public.set_updated_at();

-- Presença: PK (event_id, user_id) => uma resposta por pessoa, alterável.
create table if not exists public.event_attendees (
  event_id    uuid not null references public.events (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  status      text not null check (status in ('going', 'not_going', 'maybe')),
  updated_at  timestamptz not null default now(),
  primary key (event_id, user_id)
);

drop trigger if exists event_attendees_updated_at on public.event_attendees;
create trigger event_attendees_updated_at
  before update on public.event_attendees
  for each row execute function public.set_updated_at();

-- Lista colaborativa: quem adicionou é preenchido automaticamente (auth.uid()).
create table if not exists public.event_items (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references public.events (id) on delete cascade,
  description text not null check (char_length(btrim(description)) between 1 and 120),
  added_by    uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at  timestamptz not null default now()
);

create index if not exists event_items_event_idx on public.event_items (event_id, created_at);

-- ---------------------------------------------------------------------
-- RLS e permissões
-- ---------------------------------------------------------------------
alter table public.events          enable row level security;
alter table public.event_attendees enable row level security;
alter table public.event_items     enable row level security;

revoke all on table public.events, public.event_attendees, public.event_items from anon, authenticated;

-- events: criar = membro; editar/excluir = criador ou admin
grant select, insert, delete on public.events to authenticated;
grant update (title, description, location, event_date, event_time, category)
  on public.events to authenticated;

drop policy if exists events_select on public.events;
create policy events_select on public.events
  for select to authenticated using ((select public.is_member()));

drop policy if exists events_insert on public.events;
create policy events_insert on public.events
  for insert to authenticated
  with check ((select public.is_member()) and created_by = (select auth.uid()));

drop policy if exists events_update on public.events;
create policy events_update on public.events
  for update to authenticated
  using ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())))
  with check ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())));

drop policy if exists events_delete on public.events;
create policy events_delete on public.events
  for delete to authenticated
  using ((select public.is_member())
         and (created_by = (select auth.uid()) or (select public.is_admin())));

-- event_attendees: cada pessoa gerencia apenas a própria resposta
grant select, insert, delete on public.event_attendees to authenticated;
grant update (status) on public.event_attendees to authenticated;

drop policy if exists event_attendees_select on public.event_attendees;
create policy event_attendees_select on public.event_attendees
  for select to authenticated using ((select public.is_member()));

drop policy if exists event_attendees_insert on public.event_attendees;
create policy event_attendees_insert on public.event_attendees
  for insert to authenticated
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists event_attendees_update on public.event_attendees;
create policy event_attendees_update on public.event_attendees
  for update to authenticated
  using ((select public.is_member()) and user_id = (select auth.uid()))
  with check ((select public.is_member()) and user_id = (select auth.uid()));

drop policy if exists event_attendees_delete on public.event_attendees;
create policy event_attendees_delete on public.event_attendees
  for delete to authenticated
  using ((select public.is_member()) and user_id = (select auth.uid()));

-- event_items: qualquer membro adiciona; exclui quem adicionou, o criador do evento ou admin
grant select, insert, delete on public.event_items to authenticated;

drop policy if exists event_items_select on public.event_items;
create policy event_items_select on public.event_items
  for select to authenticated using ((select public.is_member()));

drop policy if exists event_items_insert on public.event_items;
create policy event_items_insert on public.event_items
  for insert to authenticated
  with check ((select public.is_member()) and added_by = (select auth.uid()));

drop policy if exists event_items_delete on public.event_items;
create policy event_items_delete on public.event_items
  for delete to authenticated
  using (
    (select public.is_member())
    and (
      added_by = (select auth.uid())
      or (select public.is_admin())
      or exists (select 1 from public.events e
                  where e.id = event_items.event_id and e.created_by = (select auth.uid()))
    )
  );

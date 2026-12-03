-- =====================================================================
-- 0006_storage.sql
-- Buckets PRIVADOS de imagens, políticas de acesso por caminho e
-- funções de administração (uso de espaço e arquivos órfãos).
-- Depende de: 0001 a 0005.
--
-- Estrutura dos caminhos (dentro de cada bucket):
--   avatars/{user_id}/avatar.jpg
--   posts/{user_id}/{uuid}.jpg  e  {uuid}_t.jpg (miniatura)
--   pets/{pet_id}/{uuid}.jpg
--   movies/{user_id}/{uuid}.jpg   (pôster manual; pôsteres do TMDB não são
--                                  copiados: usamos o CDN do TMDB)
-- Observação: para movies usamos a pasta do USUÁRIO (e não do filme, como
-- no exemplo do prompt) porque a política precisa validar a posse.
-- =====================================================================

-- Buckets privados. Limite de tamanho e tipo valem NO SERVIDOR, mesmo que
-- alguém burle o JavaScript.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars', 'avatars', false, 1048576, array['image/jpeg']),   -- 1 MB
  ('posts',   'posts',   false, 2097152, array['image/jpeg']),   -- 2 MB
  ('pets',    'pets',    false, 2097152, array['image/jpeg']),   -- 2 MB
  ('movies',  'movies',  false, 1048576, array['image/jpeg'])    -- 1 MB
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- ---------------------------------------------------------------------
-- Políticas em storage.objects
-- (storage.foldername(name))[1] = primeira pasta do caminho
-- ---------------------------------------------------------------------
drop policy if exists nf_storage_select on storage.objects;
create policy nf_storage_select on storage.objects
  for select to authenticated
  using (
    bucket_id in ('avatars', 'posts', 'pets', 'movies')
    and (select public.is_member())
  );

drop policy if exists nf_storage_insert on storage.objects;
create policy nf_storage_insert on storage.objects
  for insert to authenticated
  with check (
    (select public.is_member())
    and (
      (bucket_id in ('avatars', 'posts', 'movies')
         and (storage.foldername(name))[1] = (select auth.uid())::text)
      or
      -- pets: a pasta é o id de um pet que JÁ existe (cadastre o pet primeiro)
      (bucket_id = 'pets'
         and exists (select 1 from public.pets p
                      where p.id::text = (storage.foldername(name))[1]))
    )
  );

-- Somente avatars aceita UPDATE (substituir avatar.jpg com upsert)
drop policy if exists nf_storage_update on storage.objects;
create policy nf_storage_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars' and (select public.is_member())
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars' and (select public.is_member())
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists nf_storage_delete on storage.objects;
create policy nf_storage_delete on storage.objects
  for delete to authenticated
  using (
    (select public.is_member())
    and (
      (select public.is_admin())
      or (bucket_id in ('avatars', 'posts', 'movies')
            and (storage.foldername(name))[1] = (select auth.uid())::text)
      or bucket_id = 'pets'   -- pets são coletivos: qualquer membro troca a foto
    )
    and bucket_id in ('avatars', 'posts', 'pets', 'movies')
  );

-- ---------------------------------------------------------------------
-- Administração: uso de espaço (para o painel e o monitoramento do plano
-- gratuito) e detecção de arquivos órfãos.
-- Apagar linhas de storage.objects por SQL NÃO remove o arquivo real: a
-- remoção deve ser feita pela API do Storage (o app faz isso).
-- ---------------------------------------------------------------------
create or replace function public.admin_storage_usage()
returns table (bucket text, file_count bigint, total_bytes bigint)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select o.bucket_id::text,
         count(*)::bigint,
         coalesce(sum((o.metadata ->> 'size')::bigint), 0)::bigint
    from storage.objects o
   group by o.bucket_id
   order by o.bucket_id;
end;
$$;

create or replace function public.admin_database_size()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  return pg_database_size(current_database());
end;
$$;

-- Arquivos que existem no Storage mas não são referenciados por nenhuma
-- linha (e têm mais de 1 hora, para não pegar uploads em andamento).
create or replace function public.admin_list_storage_orphans()
returns table (object_bucket text, object_name text, size_bytes bigint, object_created_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  return query
  select o.bucket_id::text, o.name::text,
         coalesce((o.metadata ->> 'size')::bigint, 0)::bigint,
         o.created_at
    from storage.objects o
   where o.created_at < now() - interval '1 hour'
     and (
       (o.bucket_id = 'posts' and not exists (
          select 1 from public.post_images i
           where i.storage_path = o.name or i.thumb_path = o.name))
       or (o.bucket_id = 'avatars' and not exists (
          select 1 from public.profiles p where p.avatar_path = o.name))
       or (o.bucket_id = 'pets' and not exists (
          select 1 from public.pets p where p.photo_path = o.name))
       or (o.bucket_id = 'movies'
           and not exists (select 1 from public.movie_suggestions s where s.custom_poster_path = o.name)
           and not exists (select 1 from public.watched_movies w where w.custom_poster_path = o.name))
     )
   order by o.created_at;
end;
$$;

revoke all on function public.admin_storage_usage()        from public, anon;
revoke all on function public.admin_database_size()        from public, anon;
revoke all on function public.admin_list_storage_orphans() from public, anon;
grant execute on function public.admin_storage_usage()        to authenticated;
grant execute on function public.admin_database_size()        to authenticated;
grant execute on function public.admin_list_storage_orphans() to authenticated;

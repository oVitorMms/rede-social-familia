-- =====================================================================
-- 0007_realtime.sql
-- Habilita o Supabase Realtime (Postgres Changes) nas tabelas que
-- precisam de atualização ao vivo. O Realtime respeita a RLS: cada
-- usuário só recebe eventos de linhas que a política SELECT permite.
--
-- Nota: eventos de DELETE só carregam a chave primária. Por isso o app
-- trata exclusões removendo o item pelo id, sem depender de filtros.
-- Depende de: 0001 a 0005.
-- =====================================================================

do $$
declare
  v_table text;
begin
  foreach v_table in array array[
    'posts', 'post_images', 'comments', 'reactions', 'poll_votes',
    'events', 'event_attendees', 'event_items',
    'movie_rounds', 'movie_suggestions', 'movie_votes',
    'watched_movies', 'movie_ratings', 'pets'
  ]
  loop
    if not exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end;
$$;

-- =====================================================================
-- 0008_cron.sql
-- Agenda o encerramento automático das rodadas de filme NO SERVIDOR
-- (não depende de navegador aberto).
--
-- PRÉ-REQUISITO (manual): ative a extensão pg_cron em
--   Supabase > Database > Extensions > procure "pg_cron" > ligue.
-- Depois execute este arquivo.
--
-- A cada 15 minutos o job chama auto_close_due_rounds(), que fecha as
-- rodadas cujo closes_at já passou. É idempotente: se uma execução falhar
-- ou atrasar, a próxima corrige. O horário de fechamento (sábado 15:00,
-- fuso America/Sao_Paulo) vem de family_settings, não do cron.
-- =====================================================================

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise exception
      'A extensão pg_cron não está ativa. Ative em Database > Extensions e execute este arquivo novamente.';
  end if;
end;
$$;

-- schedule() com o mesmo nome substitui o job existente (seguro repetir).
select cron.schedule(
  'nossa-familia-close-movie-rounds',
  '*/15 * * * *',
  $$select public.auto_close_due_rounds();$$
);

-- Para conferir:  select jobname, schedule, active from cron.job;
-- Histórico:      select * from cron.job_run_details order by start_time desc limit 10;

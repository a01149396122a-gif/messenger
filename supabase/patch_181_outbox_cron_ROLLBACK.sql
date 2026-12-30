-- ============================================================
-- patch_181_outbox_cron_ROLLBACK.sql
-- يرجّع الحالة اللي كانت قبل patch_181_outbox_cron.sql
-- ============================================================

begin;

-- الجدولة الأول: من غير كده الدورة هتفضل تنادي دالة مش موجودة.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'notification-outbox') then
      perform cron.unschedule('notification-outbox');
    end if;
  end if;
exception
  when others then
    raise notice 'إلغاء جدولة notification-outbox فشل: %', sqlerrm;
end;
$$;

drop function if exists public.run_notification_outbox();

commit;

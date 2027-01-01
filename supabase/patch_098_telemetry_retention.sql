-- patch_098_telemetry_retention.sql
-- الاحتفاظ بجداول التليمتري: كرون يومي واحد بيمسح الأقدم من الحدود دي.
--
--   activity_pings  ٣٠ يوم   (صف كل ١٠ دقايق لكل مستخدم نشط — بتنمو للأبد)
--   push_sent       ٩٠ يوم   (سجل إرسال الإشعارات)
--   b2_usage        ١ سنة    (قياس استهلاك B2 اليومي من patch_084)
--
-- مش بيمس messages ولا أي جدول مستخدمين: رسايل الشات ليها مسارها
-- (private.purge_expired_messages) والحسابات ما تتمسحش من هنا.
--
-- التوقيت: 04:47 UTC يوميًا — بعيد عن :17/:37 و04:23 (b2-usage) و03:15
-- (media-retention).
--
-- التحقق بعد التطبيق:
--   select jobname, schedule, active from cron.job where jobname='telemetry-retention';
--   select private.purge_old_telemetry();   -- بيرجع عدّاد لكل جدول

begin;

create or replace function private.purge_old_telemetry()
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_pings integer := 0;
  v_push  integer := 0;
  v_usage integer := 0;
begin
  delete from public.activity_pings where created_at < now() - interval '30 days';
  get diagnostics v_pings = row_count;

  delete from public.push_sent where sent_at < now() - interval '90 days';
  get diagnostics v_push = row_count;

  delete from public.b2_usage where at < now() - interval '365 days';
  get diagnostics v_usage = row_count;

  return jsonb_build_object(
    'activity_pings_30d', v_pings,
    'push_sent_90d', v_push,
    'b2_usage_365d', v_usage
  );
end;
$$;

revoke execute on function private.purge_old_telemetry() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'telemetry-retention') then
      perform cron.unschedule('telemetry-retention');
    end if;
    perform cron.schedule(
      'telemetry-retention',
      '47 4 * * *',
      'select private.purge_old_telemetry();'
    );
  end if;
exception when others then
  null;
end;
$$;

commit;

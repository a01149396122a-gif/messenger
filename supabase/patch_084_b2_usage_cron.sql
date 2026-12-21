-- patch_084_b2_usage_cron.sql
-- قياس استهلاك B2 مرة كل يوم.
--
-- دالة media-cleanup بوضع mode=usage بتسجل صف في public.b2_usage
-- (بايتات / عدد أوبجكتس / نسبة من الـ 10 جيجا) وبتحذّر لما النسبة تعدّي
-- 80%. بس مفيش أي job مجدول كان بيناديها: آخر صف في الجدول كان من
-- 2026-12-20 والبقية كلها نداءات يدوية. يعني التنبيه بتاع 80% مكانش
-- هيفتح أصلاً، وده اللي يخلّي حد ياخد باله إن المساحة بتتملى.
--
-- النداء بيمشي على نفس مسار البوش الموجود: private.push_config + pg_net،
-- زي private.sweep_status_media بالظبط، فالسر والعنوان مش مكررين في مكان
-- تاني. مفيش أي حاجة جديدة على العميل.
--
-- التوقيت: 04:23 UTC كل يوم — بعيد عن jobs الساعة (:17 التنظيف، :37
-- مسح الحالات) وعن media-retention (03:15) عشان ما يتزاحموش.
--
-- التحقق بعد التطبيق:
--   select jobname, schedule, command, active from cron.job where jobname='b2-usage';
--   select private.sweep_b2_usage();               -- بيرجع request id
--   -- بعد ثواني: شوف آخر صف في public.b2_usage (at, bytes, objects, percent).

begin;

create or replace function private.sweep_b2_usage()
returns bigint
language plpgsql
security definer
set search_path = private, public, pg_temp
as $$
declare
  cfg   private.push_config;
  v_url text;
  v_req bigint;
begin
  select * into cfg from private.push_config where id;
  if cfg.url is null or cfg.url = '' or position('PUT_PROJECT_REF' in cfg.url) > 0
     or cfg.secret is null or char_length(cfg.secret) < 24 then
    return null;
  end if;

  v_url := replace(cfg.url, '/functions/v1/push', '/functions/v1/media-cleanup');
  if v_url = cfg.url then
    return null;
  end if;

  select net.http_post(
    url := v_url,
    headers := jsonb_strip_nulls(jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', cfg.secret,
      'apikey', cfg.apikey,
      'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end
    )),
    body := jsonb_build_object('mode', 'usage'),
    timeout_milliseconds := 20000
  ) into v_req;

  return v_req;
end;
$$;

revoke execute on function private.sweep_b2_usage() from public, anon, authenticated;

-- الجدولة كل يوم. لو pg_cron مش متاح، الدالة بتفضل موجودة والنداء اليدوي شغال.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'b2-usage') then
      perform cron.unschedule('b2-usage');
    end if;
    perform cron.schedule(
      'b2-usage',
      '23 4 * * *',
      'select private.sweep_b2_usage();'
    );
  end if;
exception when others then
  null;
end;
$$;

commit;

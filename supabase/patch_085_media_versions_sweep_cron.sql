-- patch_085_media_versions_sweep_cron.sql
-- جدولة مسح النسخ القديمة يوميًا كشبكة أمان.
--
-- قاعدة الـlifecycle على البكت هي الحل الأساسي (Keep prior versions for 1 day)،
-- والجوب ده بيمسك أي حاجة القاعدة ما مسحتهاش: نسخ أحدث من يوم، أو نسخ على
-- حساب لسه ما اتعملوش قاعدة.
--
-- الشكل زي باقي دوال private اللي بتكلّم media-cleanup: العنوان والسر من
-- private.push_config، فمفيش سر جديد بيتكتب في الداتابيز.

create or replace function private.sweep_b2_versions(p_older_than_hours integer default 24)
returns bigint
language plpgsql
security definer
set search_path = 'private', 'public', 'pg_temp'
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
    body := jsonb_build_object(
      'mode', 'versions_sweep',
      'older_than_hours', greatest(coalesce(p_older_than_hours, 24), 1)
    ),
    timeout_milliseconds := 120000
  ) into v_req;

  return v_req;
end;
$$;

revoke all on function private.sweep_b2_versions(integer) from public, anon, authenticated;
grant execute on function private.sweep_b2_versions(integer) to service_role;

-- 04:35 بعد جوب القياس (04:23) عشان القياس يقرا الحالة الصح بعده.
do $$
begin
  perform cron.unschedule('b2-versions-sweep');
exception when others then
  null;
end
$$;

select cron.schedule('b2-versions-sweep', '35 4 * * *', $$select private.sweep_b2_versions(24)$$);

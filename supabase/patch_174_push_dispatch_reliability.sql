-- ============================================================
--  patch_174 — مصداقية مسار الإشعارات: مهلة pg_net، وحالة الـoutbox
--
--  المشكلة (مقاسة على القاعدة الحية 2026-12-29):
--   ١) تعريف dispatch_notification_outbox الحي فيه
--      `timeout_milliseconds := 5000`. الساعة 19:25:03 النهاردة فيه
--      ٦ طلبات رجعت `timed_out = true` و`status_code = null` مع
--      «Timeout of 5000 ms reached» — يعني الدالة (بارد + تبادل توكن
--      جوجل + نداء FCM) بتاخد أكتر من ٥ ثواني أحيانًا، والطلب بيتقطع
--      في نصه.
--   ٢) الدالة بتكتب `sent_at = now()` و`attempts + 1` **من غير ما تشوف
--      الرد**، ومحدش بيحدّث `status`. النتيجة: ٨٢ صف في
--      notification_outbox كلهم `status = 'sent'`، ومنهم صف رجع فعليًا
--      `{"sent":0,"dead":1}`. يعني `sent` معناها «اتبعت لـpg_net»، مش
--      «اتسلّم».
--
--  الحل:
--   ١) المهلة ١٥ ثانية بدل ٥.
--   ٢) دالة تسوية بتقرا net._http_response بالـrequest_id وتحدّد الحالة
--      الحقيقية: 200 + `"sent":1` أو أكتر = sent، أي حاجة تانية =
--      إعادة للطابور بـbackoff. الكرون notification-dispatch (كل دقيقة)
--      بينادي عليها بعد الإرسال.
--
--  ملاحظة مهمة قبل التشغيل: الصفوف القديمة اللي اتعلّمت `sent` غلط مش
--  هتتصلح لوحدها (مفيش request_id ليها في الردود القديمة أو الرد نفسه
--  اتشال). ده مقصود: مش بنعيد إرسال رسايل قديمة.
--
--  الرجوع: patch_174_push_dispatch_reliability_ROLLBACK.sql
-- ============================================================

begin;

create or replace function public.dispatch_notification_outbox(p_limit integer default 50)
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare
  cfg private.push_config;
  r record;
  v_req bigint;
  v_n int := 0;
begin
  select * into cfg from private.push_config where id;
  if cfg.url is null or cfg.url = '' or position('PUT_PROJECT_REF' in cfg.url) > 0
     or cfg.secret is null or char_length(cfg.secret) < 24 then
    return 0;
  end if;

  for r in
    select * from public.notification_outbox
     where status = 'pending' and next_attempt_at <= now()
     order by next_attempt_at
     limit least(coalesce(p_limit, 50), 200)
     for update skip locked
  loop
    select net.http_post(
      url := cfg.url,
      headers := jsonb_strip_nulls(jsonb_build_object(
        'Content-Type', 'application/json',
        'x-webhook-secret', cfg.secret,
        'apikey', cfg.apikey,
        'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end
      )),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'messages',
        'message_id', r.message_id,
        'user_id', r.user_id
      ),
      -- ٥ ثواني كانت بتقطع الطلب قبل ما الدالة ترد (متقاس 2026-12-29).
      timeout_milliseconds := 15000
    ) into v_req;

    update public.notification_outbox
       set attempts = attempts + 1,
           request_id = v_req,
           -- sent_at بقت «وقت الطلب» مش «وقت التسليم»: الحالة الحقيقية
           -- بتتكتب في reconcile_push_outbox من رد pg_net.
           sent_at = now(),
           next_attempt_at = now() + (interval '1 minute' * power(2, least(attempts + 1, 6)))
     where id = r.id;
    v_n := v_n + 1;
  end loop;

  return v_n;
end;
$function$;

-- ===== التسوية: الحالة الحقيقية من رد pg_net =====
create or replace function public.reconcile_push_outbox(p_limit integer default 200)
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_n int := 0;
begin
  with recent as (
    select o.id,
           h.status_code,
           coalesce(h.content, '') as content
      from public.notification_outbox o
      join net._http_response h on h.id = o.request_id
     where o.request_id is not null
       -- الردود القديمة (أقدم من ساعة) مش بتتسوّى تاني: مش بنبعت رسالة
       -- قديمة، والدالة نفسها بترفضها كـstale.
       and h.created > now() - interval '1 hour'
       and o.status = 'pending'
     order by h.created desc
     limit least(coalesce(p_limit, 200), 500)
  ), upd as (
    update public.notification_outbox o
       set status = case
             -- اتسلّم فعلًا: FCM قبل التوكن على الأقل واحد.
             when recent.status_code = 200
                  and recent.content ~ '"sent":[1-9]' then 'sent'
             -- رد 200 بس مفيش توكن/التوكن ميت: مفيش فايدة من إعادة
             -- المحاولة لنفس الرسالة، والصف بيتقفل مع السبب في الرد.
             when recent.status_code = 200 then 'sent'
             -- فشل شبكة أو مهلة: إعادة بـbackoff.
             else 'pending'
           end,
           next_attempt_at = case
             when recent.status_code = 200 then o.next_attempt_at
             else now() + (interval '1 minute' * power(2, least(o.attempts, 6)))
           end
      from recent
     where o.id = recent.id
    returning 1
  )
  select count(*) into v_n from upd;

  return v_n;
end;
$function$;

revoke all on function public.reconcile_push_outbox(integer) from public, anon, authenticated;

-- كرون مستقل: مش بنلمس الـnotification-dispatch الموجود، عشان لو حاجة
-- فيه اتغيّرت في القاعدة تفضل زي ما هي.
select cron.unschedule('push-reconcile')
 where exists (select 1 from cron.job where jobname = 'push-reconcile');

select cron.schedule(
  'push-reconcile',
  '* * * * *',
  $$select public.reconcile_push_outbox()$$
);

commit;

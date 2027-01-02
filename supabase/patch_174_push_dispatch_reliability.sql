-- ============================================================
--  patch_174 — مسار الإشعارات: مهلة pg_net، وتسجيل رد الدالة
--
--  المشكلة (مقاسة على القاعدة الحية 2026-12-29):
--   ١) dispatch_notification_outbox فيها `timeout_milliseconds := 5000`.
--      الساعة 19:25:03 النهاردة فيه ٦ طلبات رجعت `timed_out = true` مع
--      «Timeout of 5000 ms reached» — الدالة (بارد + تبادل توكن جوجل +
--      نداء FCM) بتاخد أكتر من ٥ ثواني أحيانًا، والطلب بيتقطع في نصه
--      والرسالة بتضيع من غير أثر.
--   ٢) check_notification_outbox بتحوّل الصف لـ`sent` لما الرد 2xx، بس
--      مش بتسجّل **محتوى الرد**. رد زي `{"sent":0,"dead":1}` بيتسجل
--      `sent` والسبب بيضيع — يعني الـoutbox بتقول «اتبعت» ومحدش عارف
--      إن FCM رفض التوكن.
--
--  الحل: المهلة ١٥ ثانية، والرد نفسه بيتخزن في last_error (العمود موجود
--  ومش مستخدم في حالة النجاح)، فبقى ممكن تشوف من الجدول: `sent:1` ولا
--  `dead:1` ولا `failed`.
--
--  ملاحظة: مش بنغيّر منطق check_notification_outbox في الحالات الفاشلة
--  ولا الـbackoff — نفس السلوك بالحرف.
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
declare cfg private.push_config; r record; v_req bigint; v_n int := 0;
begin
 select * into cfg from private.push_config where id;
 if cfg.url is null or cfg.url = '' or position('PUT_PROJECT_REF' in cfg.url) > 0
 or cfg.secret is null or char_length(cfg.secret) < 24 then return 0; end if;
 for r in select * from public.notification_outbox
 where status = 'pending' and next_attempt_at <= now()
 order by next_attempt_at limit least(coalesce(p_limit,50),200)
 for update skip locked
 loop
 select net.http_post(url := cfg.url,
 headers := jsonb_strip_nulls(jsonb_build_object('Content-Type','application/json','x-webhook-secret',cfg.secret,'apikey',cfg.apikey,'Authorization',case when cfg.apikey is null then null else 'Bearer '||cfg.apikey end)),
 body := jsonb_build_object('type','INSERT','table','messages','message_id',r.message_id,'user_id',r.user_id),
 -- ٥ ثواني كانت بتقطع الطلب قبل ما الدالة ترد (متقاس 2026-12-29).
 timeout_milliseconds := 15000) into v_req;
 update public.notification_outbox
 set attempts = attempts + 1, request_id = v_req, sent_at = now(),
 next_attempt_at = now() + (interval '1 minute' * power(2, least(attempts + 1, 6)))
 where id = r.id;
 v_n := v_n + 1;
 end loop;
 return v_n;
end; $function$;

create or replace function public.check_notification_outbox()
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare v_n int := 0;
begin
 with failed as (
   select o.id, r.status_code, r.error_msg
   from public.notification_outbox o
   left join net._http_response r on r.id = o.request_id
   where o.status = 'pending' and o.request_id is not null
     and ((r.id is not null and (r.status_code is null or r.status_code >= 400))
          or (r.id is null and o.sent_at < now() - interval '5 minutes'))
 ), upd as (
   update public.notification_outbox o
   set status = case when o.attempts >= 5 then 'failed' else 'pending' end,
       last_error = coalesce(f.status_code::text || ' ' || f.error_msg, 'no response'),
       request_id = null
   from failed f where o.id = f.id
   returning o.id
 ) select count(*) into v_n from upd;

 -- اتسلّم للدالة (2xx): الحالة sent، **والرد نفسه بيتسجل** عشان يبان
 -- `sent:1` من `dead:1` من غير ما تفتح لوج الدالة.
 update public.notification_outbox o
 set status = 'sent',
     last_error = left(coalesce(r.content, ''), 200)
 from net._http_response r
 where o.status = 'pending' and o.request_id = r.id
   and r.status_code between 200 and 299;

 return v_n;
end; $function$;

commit;

-- ── الصلاحيات: مش للعامة. الدوال دي بتتنادى من pg_cron/service_role بس ──
revoke all on function public.dispatch_notification_outbox(integer) from public;
revoke all on function public.check_notification_outbox() from public;
grant execute on function public.dispatch_notification_outbox(integer) to service_role;
grant execute on function public.check_notification_outbox() to service_role;

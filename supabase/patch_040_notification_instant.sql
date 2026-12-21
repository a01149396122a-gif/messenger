-- patch_040_notification_instant.sql
--
-- الإشعار بقى لحظي: التريجر اللي بيكتب صف في notification_outbox بيبعت الصف
-- ده للـEdge Function على طول بـpg_net، بدل ما يستنى cron كل دقيقة.
--
-- الـcron (dispatch_notification_outbox + check_notification_outbox) سايب زي
-- ما هو وشغال كشبكة أمان: pg_net مش بيعيد المحاولة لو الطلب فشل، فالصف اللي
-- ما اتسلمش هيلقطه الـcron في الدورة الجاية.
--
-- ليه مفيش إرسال مكرر:
--   1) التريجر AFTER INSERT وبيعمل UPDATE لنفس الصف في نفس الترانساكشن.
--      يعني الصف ما بيبانش للـcron غير وهو معاه request_id وnext_attempt_at
--      في المستقبل — فالـcron مش هيشوفه "مستحق" في نفس اللحظة.
--   2) dispatch_notification_outbox بياخد الصفوف بـfor update skip locked،
--      فحتى لو اتنين cron اشتغلوا مع بعض، صف واحد بيتاخد مرة واحدة.
--   3) لو النداء اللحظي فشل (استثناء من pg_net)، بنمسك الاستثناء وبنسيب
--      الصف زي ما هو (request_id فاضي وnext_attempt_at = now()) فالـcron
--      بيلقطه في الدقيقة الجاية. يعني أسوأ حالة = سلوك النهارده.
--   4) check_notification_outbox هو اللي بيحسم النهاية: 2xx → sent،
--      خطأ أو مفيش رد بعد 5 دقايق → يرجع pending مع attempts+1 (وبعد 5
--      محاولات failed). الصف اللي اتبعت خلاص مش بيتبعت تاني.
--
-- STATUS: مكتوب هنا بس، **ماتطبقش على القاعدة**. محتاج قرار النشر.

begin;

create or replace function public.send_notification_now()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  cfg private.push_config;
  v_req bigint;
begin
  -- نفس شروط dispatch_notification_outbox: لو الإعداد ناقص، منبعتش حاجة
  -- ونسيب الصف للـcron (اللي هيرفض هو كمان لنفس السبب).
  select * into cfg from private.push_config where id;
  if cfg.url is null or cfg.url = '' or position('PUT_PROJECT_REF' in cfg.url) > 0
     or cfg.secret is null or char_length(cfg.secret) < 24 then
    return new;
  end if;

  -- صف واحد بس: message_id + user_id. نفس شكل الـbody اللي الـcron بيبعته،
  -- فالـEdge Function مش محتاجة تعرف مين اللي بعت.
  begin
    select net.http_post(
      url := cfg.url,
      headers := jsonb_strip_nulls(jsonb_build_object(
        'Content-Type', 'application/json',
        'x-webhook-secret', cfg.secret,
        'apikey', cfg.apikey,
        'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end)),
      body := jsonb_build_object('type','INSERT','table','messages',
                                 'message_id', new.message_id, 'user_id', new.user_id),
      timeout_milliseconds := 5000
    ) into v_req;
  exception when others then
    -- pg_net مش متاح أو الطلب اترفض: بنسيب الصف للـcron بدل ما نفشّل
    -- إدخال الرسالة نفسها (التريجر شغال في نفس ترانساكشن الرسالة).
    v_req := null;
  end;

  if v_req is null then
    return new;
  end if;

  -- تعليم الصف "في الطريق": request_id عشان check يلاقي الرد، و
  -- next_attempt_at بعد دقيقة عشان الـcron ما ياخدهوش في نفس اللحظة.
  update public.notification_outbox
     set request_id = v_req,
         attempts = attempts + 1,
         sent_at = now(),
         next_attempt_at = now() + interval '1 minute'
   where id = new.id
     and request_id is null;

  return new;
end;
$$;

drop trigger if exists notification_outbox_instant on public.notification_outbox;
create trigger notification_outbox_instant
  after insert on public.notification_outbox
  for each row
  execute function public.send_notification_now();

revoke execute on function public.send_notification_now() from public, anon, authenticated;
grant execute on function public.send_notification_now() to service_role;

commit;

-- للتراجع (لو احتجت):
--   drop trigger if exists notification_outbox_instant on public.notification_outbox;
--   drop function if exists public.send_notification_now();
-- بعد التراجع، الـcron يرجع هو المسار الوحيد زي الأول.

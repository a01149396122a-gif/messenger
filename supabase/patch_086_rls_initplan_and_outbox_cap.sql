-- patch_086_rls_initplan_and_outbox_cap.sql
-- تغييرين على مسار القراءة والكتابة، بعد قياس 2026-12-21 (شوف patch_085).
--
-- ١) profiles_select: is_allowed(auth.uid()) كانت بتتقيّم لكل صف، مش مرة
--    واحدة للاستعلام. ملفوفة دلوقتي في (select ...) فبقت InitPlan بيتحسب
--    مرة واحدة. السلوك زي ما هو بالحرف: نفس الشرط، نفس النتيجة للمستخدم
--    المسموح وغير المسموح (اتأكدنا: مستخدم غير معروف بيشوف 0 صف).
--    المقاس (نفس الجلسة، كاش دافي): select count(*) from profiles_public
--    6.36ms -> 3.79ms. صف واحد بـ id: 1.29ms -> 1.35ms (مفيش فرق، لأن
--    التقييم بيحصل مرة واحدة أصلاً).
--
-- ٢) tg_push_on_message: كانت بتندي dispatch_notification_outbox(50) جوّه
--    مسار حفظ الرسالة، يعني كل رسالة بتدفع تكلفة معالجة لحد 50 صف معلق.
--    بقت (5): نفس المنطق، بس بحد أقصى ٥ صفوف في المسار السريع.
--    الصفوف اللي ما اتبعتتش بتفضل status='pending' وnext_attempt_at
--    بيتأجل بـ backoff، والكرون notification-dispatch (كل دقيقة، متأكد
--    إنه active) بينادي run_notification_outbox -> dispatch(50)،
--    فمفيش صف بيتجوّع لو المحاولة الفورية فشلت أو اتأجلت.
--    المقاس: dispatch على backlog ≈ 48 صف: 11.57ms (سقف 50) -> 6.32ms
--    (سقف 5)، و43 صف فضلوا pending للكرون. على outbox فاضي الرقمين
--    واحد (مفيش شغل)، فالتحسين بيبان وقت الزحمة بس.
--
-- مش جزء من الباتش: بث chat:<id> في tg_broadcast_message (26ms) — مؤجل
-- لحد ما نحدد مين مشترك عليه فعلًا (شوف تقرير 2026-12-21).
--
-- آمن يتعاد تشغيله.

begin;

alter policy profiles_select on public.profiles
  using ((id = (select auth.uid())) or (select public.is_allowed((select auth.uid()))));

create or replace function public.tg_push_on_message()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
begin
  if new.deleted_at is not null or new.type = 'system' then
    return new;
  end if;

  insert into public.notification_outbox (message_id, user_id, chat_id)
  select new.id, cm.user_id, new.chat_id
    from public.chat_members cm
    join public.device_tokens dt on dt.user_id = cm.user_id
   where cm.chat_id = new.chat_id
     and cm.user_id <> new.sender_id
     and (cm.muted_until is null or cm.muted_until < now())
  on conflict (message_id, user_id) do nothing;

  -- إرسال فوري محدود بـ ٥ صفوف. الباقي بيتسحب بالكرون كل دقيقة،
  -- والـ backoff في dispatch_notification_outbox بيتولى المحاولات الفاشلة.
  begin
    perform public.dispatch_notification_outbox(5);
  exception when others then null;
  end;

  return new;
end;
$function$;

commit;

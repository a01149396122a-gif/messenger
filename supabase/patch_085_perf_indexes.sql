-- patch_085_perf_indexes.sql
-- فهرسين اتحطوا بعد قياس أداء فعلي (2026-12-21) على قاعدة الإنتاج.
--
-- ١) public.activity_pings (user_id, created_at DESC)
--    touch_last_seen() بتعمل كل نداء:
--      not exists (select 1 from activity_pings
--                   where user_id = v_me and created_at > now() - interval '10 minutes')
--    ومكانش فيه أي فهرس يخدم الشرط ده: pg_stat_user_tables كانت بتقول
--    seq_scan = 4,514 و idx_scan = 0 على الجدول. بعد الفهرس بقى
--    Index Only Scan (0.050ms مقابل 0.091ms للـ Seq Scan على 148 صف).
--
-- ٢) public.allowed_emails (lower(email))
--    is_allowed() — وهي بوابة كل طلب لأنها جوه سياسات RLS — بتقارن
--    lower(e.email) = lower(jwt->>'email'). المفتاح الأساسي على email
--    حساس لحالة الحروف، فمفيش فهرس يطابق المقارنة. الجدول عنده 13 صف
--    (صفحة واحدة) فالمخطِّط لسه بيختار Seq Scan — الفهرس هنا استعداد
--    للنمو، مش تحسين مقيس دلوقتي. مقاس فعليًا: Seq Scan 0.048ms.
--
-- اللي مِتْقاس ومِتْسجل قبل/بعد (EXPLAIN ANALYZE، بجلسة مستخدم حقيقي
-- عن طريق set local role authenticated + request.jwt.claims):
--   is_allowed()        9.14ms / 818 buffers  ->  2.18ms / 395 buffers
--   touch_last_seen()   9.05ms / 694 buffers  ->  4.87ms
--   chat_list (50)      8.45ms                ->  2.96ms
--   messages page (30) 10.01ms                ->  0.73ms
--   my_pinned_messages  5.35ms                ->  1.13ms
--   chat_presence       0.69ms                ->  0.69ms (بدون تغيير)
--   ⚠ جزء كبير من الفرق ده تسخين كاش (أول تنفيذ في الجلسة) مش الفهرس.
--   المقارنة المتحكَّم فيها (نفس الجلسة، بتعطيل index scan) على استعلام
--   activity_pings: 0.091ms Seq Scan مقابل 0.050ms Index Only Scan.
--
-- اللي لسه هو التكلفة الحقيقية (مش فهارس، ومحتاج قرار):
--   * INSERT INTO messages ≈ 105ms، منها 26ms تريجر messages_broadcast_insert
--     (بيبعت realtime.send لكل عضو في لوب) و27ms تريجر messages_push_webhook
--     (بينادي dispatch_notification_outbox(50) جوّه مسار الحفظ).
--   * سياسة profiles_select بتقيّم is_allowed(auth.uid()) لكل صف، مش مرة
--     واحدة للاستعلام.
--
-- آمن يتعاد تشغيله: if not exists.

begin;

create index if not exists activity_pings_user_created_idx
  on public.activity_pings (user_id, created_at desc);

create index if not exists allowed_emails_lower_email_idx
  on public.allowed_emails (lower(email));

analyze public.activity_pings;
analyze public.allowed_emails;

commit;

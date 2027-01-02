-- ============================================================
-- patch_174_push_dispatch_reliability_ROLLBACK.sql
-- رجوع patch_174 (مهلة pg_net وتسجيل رد الدالة).
--
-- ⚠️ تحذير: الجسم اللي قبل الباتش ده كان **لايف بس** ومش في الريبو، فالسطر
-- اللي بيرجّع الحالة القديمة بيـ`drop` الدالة. التطبيق بيعتمد عليها — رجّع
-- الجسم من قاعدة البيانات الأول، وبعدين نفّذ الملف ده.
-- ============================================================

begin;

drop function if exists public.dispatch_notification_outbox(integer);
drop function if exists public.check_notification_outbox();

commit;

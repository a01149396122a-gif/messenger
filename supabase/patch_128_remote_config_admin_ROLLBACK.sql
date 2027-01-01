-- ============================================================
-- patch_128_remote_config_admin_ROLLBACK.sql
-- رجوع patch_128 (محرّك التحكم عن بُعد + صلاحيات المالك).
--
-- ⚠️ تحذير: الجسم اللي قبل الباتش ده كان **لايف بس** ومش في الريبو، فالسطر
-- اللي بيرجّع الحالة القديمة بيـ`drop` الدالة. التطبيق بيعتمد عليها — رجّع
-- الجسم من قاعدة البيانات الأول، وبعدين نفّذ الملف ده.
-- ============================================================

begin;

-- ١) السياسات
drop policy if exists "staff can read own admin row" on public.app_admins;
drop policy if exists "only owner manages admins" on public.app_admins;

-- ٢) الدوال
drop function if exists public.is_app_owner();
drop function if exists public.is_app_staff();

-- ٣) الجداول (الـremote config بيروح معاها — التطبيق بيرجع لإعداداته المدمجة)
drop table if exists public.app_remote_config;
drop table if exists public.app_admins;

commit;

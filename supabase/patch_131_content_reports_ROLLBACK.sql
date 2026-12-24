-- ============================================================
-- patch_131 — رجوع: مسح جدول بلاغات المحتوى
-- ============================================================
-- الجدول جديد ومفيهوش بيانات مستخدمين قبل التطبيق، فالرجوع بيمسحه بالكامل.
-- لو فيه بلاغات حقيقية اتكتبت، خد نسخة منها الأول:
--   create table public.content_reports_backup as select * from public.content_reports;
-- ============================================================

begin;

drop policy if exists content_reports_insert_member on public.content_reports;
drop index if exists public.content_reports_target_idx;
drop index if exists public.content_reports_created_idx;
drop table if exists public.content_reports;

commit;

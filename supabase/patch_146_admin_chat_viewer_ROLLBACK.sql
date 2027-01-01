-- ============================================================
--  patch_146_admin_chat_viewer_ROLLBACK.sql
--  رجوع عارض محادثات المراجعة وسجل الوصول.
--
--  ملاحظة: الجدول بيتمسح، يعني السجل بيتمسح معاه. لو محتاج تحتفظ
--  بالسجل، اعمل نسخة (create table public.admin_access_log_backup as
--  select * from public.admin_access_log) قبل ما تشغّل الملف ده.
-- ============================================================

begin;

drop function if exists public.admin_access_log_read(integer, timestamptz);
drop function if exists public.admin_chat_messages(uuid, timestamptz, integer);
drop function if exists public.admin_chat_search(text, integer);

drop table if exists public.admin_access_log;

commit;

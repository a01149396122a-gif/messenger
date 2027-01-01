-- ============================================================
--  patch_150 — فريق المراجعة يقدر يقرا ميديا المحادثات
-- ============================================================
-- ليه: عارض المحادثات في لوحة المالك بيعرض الصورة/الفيديو/الصوت/الملصق
-- نفسه (مش اسمه) عشان المراجع يحكم على البلاغ. لكن سياسات التخزين
-- الحالية (`chat_media_select` + `chat_media_select_forwarded` من
-- patch_088) بتسمح بالقراءة **لأعضاء المحادثة بس**. المالك مش عضو في
-- محادثات الناس، فتوقيع اللينك بيرجع مرفوض والصورة بتفضل سبينر للأبد.
--
-- السياسة دي بتضيف مسار قراءة واحد للفريق، مقصور على:
--   * bucket_id في ('chat-media', 'stickers')
--   * و is_app_staff() = true
--
-- مقصود إنها منفصلة عن سياسات الأعضاء: تتراجع لوحدها بـdrop، وما
-- توسّعش صلاحية أي مستخدم عادي.
--
-- التراجع: patch_150_staff_media_read_ROLLBACK.sql

drop policy if exists chat_media_select_staff on storage.objects;
create policy chat_media_select_staff on storage.objects
  for select to authenticated
  using (
    bucket_id in ('chat-media', 'stickers')
    and public.is_app_staff()
  );

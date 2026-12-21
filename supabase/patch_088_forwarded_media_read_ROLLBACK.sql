-- التراجع عن patch_088: بيشيل سياسة القراءة الخاصة بالرسايل المحوّلة.
-- الرسايل نفسها ما بتتلمسش؛ بس القراءة بترجع لقاعدة المسار القديمة.
drop policy if exists chat_media_select_forwarded on storage.objects;

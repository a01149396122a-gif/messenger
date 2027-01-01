-- patch_088_forwarded_media_read.sql
--
-- تحويل رسالة فيها صورة/فويس/ملف بيحفظ **نفس مسار التخزين** في الرسالة
-- الجديدة (مفيش رفع تاني، فالملف واحد على السيرفر مهما اتحوّل). لكن
-- سياسة القراءة الحالية `chat_media_select` بتسمح بالقراءة لأعضاء
-- المحادثة اللي في أول مجلد المسار بس:
--
--   (storage.foldername(name))[1] = chat_id  AND  عضو في المحادثة دي
--
-- يعني لو عبدالله حوّل صورة من محادثة (أ) لجروب (ب)، أعضاء (ب) مش
-- هيقدروا يوقّعوا لينك للصورة، وهيظهرلهم «المرفق مش موجود» رغم إن
-- الرسالة نفسها وصلتهم. الحلّين الممكنين:
--
--   1) نرفع نسخة جديدة لكل محادثة تتحوّل لها — ده يكرّر الملف في التخزين
--      (والمستخدم طلب صريح إن ده ما يحصلش).
--   2) نسمح بالقراءة لأي عضو في أي محادثة **فيها رسالة حيّة بتشاور على
--      المسار ده**. الملف يفضل واحد، والصلاحية بتتبع الرسالة نفسها.
--
-- السياسة دي بتنفّذ الحل التاني. مفيش توسيع للصلاحية: لازم تكون عضو في
-- محادثة فيها رسالة غير محذوفة ومسارها هو نفس مسار الملف.
--
-- ليه مش في نفس سياسة `chat_media_select`؟ عشان تفضل قابلة للتراجع
-- لوحدها (drop policy) من غير ما نلمس سياسة الرفع/القراءة الأصلية.
--
-- التراجع: patch_088_forwarded_media_read_ROLLBACK.sql

drop policy if exists chat_media_select_forwarded on storage.objects;
create policy chat_media_select_forwarded on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-media'
    and exists (
      select 1
        from public.messages m
        join public.chat_members cm on cm.chat_id = m.chat_id
       where cm.user_id = (select auth.uid())
         and m.deleted_at is null
         and (m.metadata ->> 'path') = storage.objects.name
    )
  );

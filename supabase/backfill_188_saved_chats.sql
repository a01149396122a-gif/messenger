-- backfill_188_saved_chats.sql
-- ⚠️ ده **مش patch** — ده سكربت تعبئة بيانات اتشغّل مرة واحدة باليد.
-- اتسمّى زمان `patch_188_saved_backfill.sql` وكان بيتحسب باتش في الحارس
-- (رقم 188 مكرر مع patch_188_saved_flag.sql، وكان بيطلب rollback لسكربت
-- بيانات). اتسمّى من جديد عشان الحارس يقراه على حقيقته: سكربت، مش migration.
-- سطر `schema_migrations` بيفضل باسمه القديم `patch_188_saved_backfill`
-- (متلمسناهوش) — والاتنين بيشاوروا على نفس الشغل.
-- التعبئة نفسها: ٢٣ صف (سطر schema_migrations بيقول كده).

-- patch_188_saved_backfill.sql
--
-- تعبئة `chats.is_saved` للصفوف الموجودة. **مايتشغّلش قبل patch_188_saved_flag.sql**
-- (لأن العمود مش موجود قبله).
--
-- ⚠️ تعديل بيانات على الإنتاج: الجزء الأول (العدّ) بيتشغّل ويتقرأ قبل
-- الجزء الثاني (الـUPDATE). القاعدة اللي متفقين عليها: العدد يتقال قبل
-- التنفيذ.
--
-- تعريف «صف محفوظات قديم»: نوعه group، وعنوانه عنوان المحفوظات، وعنده
-- عضو واحد بس، والعضو ده هو نفسه created_by. الشرط الأخير مهم: جروب
-- اتعمل من حد تاني واتشال منه كل الأعضاء غير المنشئ مش محفوظات.

-- ============================================================
-- ١) العدّ — شغّل ده الأول
-- ============================================================
select count(*) as saved_rows_to_mark
  from public.chats c
 where c.type = 'group'
   and c.is_saved = false
   and c.created_by is not null
   and c.title = 'الرسائل المحفوظة'
   and (select count(*) from public.chat_members m where m.chat_id = c.id) = 1
   and exists (
     select 1 from public.chat_members m2
      where m2.chat_id = c.id and m2.user_id = c.created_by
   );

-- ============================================================
-- ٢) الصفوف نفسها (للمراجعة قبل التنفيذ)
-- ============================================================
select c.id, c.created_by, c.created_at, c.title
  from public.chats c
 where c.type = 'group'
   and c.is_saved = false
   and c.created_by is not null
   and c.title = 'الرسائل المحفوظة'
   and (select count(*) from public.chat_members m where m.chat_id = c.id) = 1
   and exists (
     select 1 from public.chat_members m2
      where m2.chat_id = c.id and m2.user_id = c.created_by
   )
 order by c.created_at;

-- ============================================================
-- ٣) التنفيذ — بعد الموافقة على العدد
--    خُد قايمة الـid من استعلام ٢ وحطها هنا بالحرف، عشان الرجوع يكون
--    بنفس القايمة بالظبط (مفيش شرط بيتحسب تاني).
-- ============================================================
begin;

update public.chats
   set is_saved = true
 where id = any (array[
   -- '00000000-0000-0000-0000-000000000000'::uuid
 ]);

commit;

-- للتحقق:
--   select count(*) from public.chats where is_saved;  -- لازم يساوي عدد ١

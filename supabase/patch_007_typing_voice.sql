-- ============================================================
-- patch_007_typing_voice.sql
--
-- إضافي بالكامل: مفيش أي عمود بيتغير ومفيش أي صف بيتلمس.
--   1) مؤشر "بيكتب": سياسة insert على realtime.messages تسمح للعضو
--      يبعت حدث typing على قناة الشات بتاعه بس.
--   2) نوع رسالة جديد: voice (الملف نفسه في chat-media زي الصور).
--
-- لو حصل أي خطأ في (1) والداتابيز مش فيها عمود realtime.messages.event،
-- شيل شرط الـ event وسيب الباقي زي ما هو.
-- ============================================================


-- ------------------------------------------------------------
-- 1) البث من العميل: typing بس
--
-- لحد دلوقتي كل البث كان من التريجر (realtime.send) ومفيش insert
-- للعميل خالص. مؤشر الكتابة مؤقت بطبيعته، فبدل ما نعمل جدول + تنظيف
-- دوري، بنسمح للعضو يبعت حدث اسمه typing على topic الشات بتاعه هو.
--
-- مهم: الشرطين مع بعض —
--   * is_chat_member: ما يقدرش يبعت على شات مش عضو فيه.
--   * event = 'typing': ما يقدرش يزوّر read_receipt أو message_changed
--     أو member_removed على زمايله في الشات.
-- الاستقبال زي ما هو (chat_members_can_receive) — مفيش تغيير.
-- ------------------------------------------------------------

drop policy if exists chat_members_can_send_typing on realtime.messages;
create policy chat_members_can_send_typing
  on realtime.messages
  for insert
  to authenticated
  with check (
    realtime.messages.extension = 'broadcast'
    and realtime.messages.event = 'typing'
    and public.is_chat_member(public.realtime_topic_chat())
  );


-- ------------------------------------------------------------
-- 2) نوع رسالة جديد: voice
--
-- نفس قيد patch_005 بالحرف + 'voice'. الصوت بيتخزن في نفس الـ bucket
-- وبنفس المسار chat-media/<chat_id>/<uid>/<file>، ومعلوماته في metadata
-- زي الصور: path/name/size/mime/duration.
-- ------------------------------------------------------------

alter table public.messages
  drop constraint if exists messages_type_check;

alter table public.messages
  add constraint messages_type_check
  check (type in ('text', 'image', 'file', 'voice', 'system'));


-- ============================================================
-- خلاص.
-- ============================================================

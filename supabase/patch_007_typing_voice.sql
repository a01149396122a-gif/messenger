-- ============================================================
--  patch_007_typing_voice.sql
--
--  إضافتين فقط:
--   1) سياسة insert على realtime.messages تسمح للعضو يبعت حدث
--      "typing" على محادثته بس. شرط اسم الحدث هو الحماية الأهم:
--      من غيره العضو يقدر يزوّر read_receipt أو member_removed
--      لباقي أعضاء المحادثة.
--   2) 'voice' ضمن أنواع الرسائل في messages_type_check.
--
--  الاستقبال زي ما هو (chat_members_can_receive).
--  آمن يتشغّل أكتر من مرة.
-- ============================================================

begin;

-- 1) البث من العميل: "typing" بس، وللعضو في نفس المحادثة بس.
--    الـ topic بييجي من الصف اللي بيتكتب، مش من realtime.topic()،
--    عشان كده بنفكّه هنا مباشرة بدل ما نستخدم realtime_topic_chat().
drop policy if exists chat_members_can_broadcast_typing on realtime.messages;
create policy chat_members_can_broadcast_typing
  on realtime.messages
  for insert
  to authenticated
  with check (
    realtime.messages.extension = 'broadcast'
    and realtime.messages.event = 'typing'
    and public.is_chat_member(
      case
        when realtime.messages.topic ~ '^chat:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
          then substring(realtime.messages.topic from 6)::uuid
        else null
      end
    )
  );

-- 2) 'voice' ضمن الأنواع المسموحة (نفس اسم القيد، وزيادة قيمة واحدة)
alter table public.messages drop constraint messages_type_check;
alter table public.messages add constraint messages_type_check
  check (type = any (array['text'::text, 'image'::text, 'file'::text, 'voice'::text, 'system'::text]));

commit;

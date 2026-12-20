-- patch_018_realtime_message_trigger.sql
--
-- المشكلة (مثبتة من الداتابيز): public.tg_broadcast_message() موجودة من
-- 000a_schema.sql بس **مش مربوطة بأي تريجر**. النتيجة: صفر أحداث
-- message_changed، والعميل اللي مستني الحدث ده (في الشات وفي الإشعارات)
-- كان بيشتغل على poll كل 30 ثانية و FCM بس.
--
-- الإصلاح: تريجرين — واحد للإدخال وواحد للتعديل.
--
-- ليه مش تريجر واحد بـ WHEN؟ تريجر `after insert or update ... when
-- (new.content is distinct from old.content ...)` بيرفضه Postgres بـ
-- 42P17: شرط الـ WHEN مينفعش يشاور على OLD في تريجر إدخال. النسخة دي
-- هي اللي اتشغّلت فعلًا، والتحقق على القاعدة الحية:
--   * إدخال رسالة → صف message_changed واحد، الـ payload فيه
--     id / seq / event / chat_id وبس.
--   * تعديل محتوى → حدث واحد.
--   * حذف ناعم → حدث واحد.
--   * تحديث metadata لوحده → ولا حدث.
--
-- مش محتاجين نضيف messages للـ publication: البث مش بيمشي على الـ
-- publication، بيمشي على realtime.messages. إضافة الجدول للـ publication
-- بتخص postgres_changes بس، وساعتها الصف كامل بمحتواه بيتنقل على السوكيت.
--
-- آمن يتشغّل أكتر من مرة.

begin;

create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id', new.chat_id,
        'seq', new.seq,
        'event', tg_op
      ),
      'message_changed',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_broadcast_message() from public, anon, authenticated;

-- 1) إدخال: دايماً. (مفيش WHEN هنا — OLD مش موجود في INSERT)
drop trigger if exists messages_broadcast_insert on public.messages;
create trigger messages_broadcast_insert
  after insert on public.messages
  for each row execute function public.tg_broadcast_message();

-- 2) تعديل: بس لما المحتوى أو الحذف الناعم يتغيروا، مش على أي لمسة صف.
drop trigger if exists messages_broadcast_update on public.messages;
create trigger messages_broadcast_update
  after update on public.messages
  for each row
  when (
    new.content    is distinct from old.content
    or new.deleted_at is distinct from old.deleted_at
  )
  execute function public.tg_broadcast_message();

-- شيل أي تريجر قديم باسم تاني لو اتحاول قبل كده
drop trigger if exists messages_broadcast on public.messages;

commit;

-- التحقق بعد التشغيل:
--   select tgname from pg_trigger
--    where tgrelid = 'public.messages'::regclass and not tgisinternal;
--   -- لازم يرجّع messages_broadcast_insert و messages_broadcast_update

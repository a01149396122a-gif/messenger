-- ============================================================
--  patch_004_guards.sql
--  شغّله بعد patch_003. آمن يتشغّل أكتر من مرة.
--
--  بيسدّ حاجتين صغيرين بس مهمين:
--   1) العميل ما يقدرش يبعت رسالة نوعها "system" (انتحال إشعارات النظام)
--   2) الرد reply_to لازم يكون على رسالة في نفس المحادثة
-- ============================================================

create or replace function public.tg_guard_message_insert()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reply_chat uuid;
begin
  -- التطبيق بيبعت text أو image بس. أي "system" جاي من العميل مرفوض.
  if new.type = 'system' then
    raise exception 'system messages are server-only';
  end if;

  if new.reply_to is not null then
    select chat_id into v_reply_chat
      from public.messages
     where id = new.reply_to;

    if v_reply_chat is null then
      raise exception 'reply target not found';
    end if;
    if v_reply_chat <> new.chat_id then
      raise exception 'reply target is in another chat';
    end if;
  end if;

  return new;
end;
$$;

revoke execute on function public.tg_guard_message_insert() from public, anon, authenticated;

drop trigger if exists messages_guard_insert on public.messages;
create trigger messages_guard_insert
  before insert on public.messages
  for each row execute function public.tg_guard_message_insert();

-- فهرس للتعديلات: بنستخدمه لاحقًا لما نزامن التعديل والحذف بمؤشر وقت.
create index if not exists messages_edited_idx
  on public.messages (chat_id, edited_at)
  where edited_at is not null;

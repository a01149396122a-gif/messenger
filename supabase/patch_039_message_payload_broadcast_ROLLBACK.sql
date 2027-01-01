-- patch_039_message_payload_broadcast_ROLLBACK.sql
-- إرجاع tg_broadcast_message لأصلها بالحرف (نسخة patch_032) لو البث الجديد
-- عمل أي مشكلة. مفيش أي تغيير في الداتا — الدالة بس.
--
-- بعد تشغيله: العميل الجديد بيكمل شغال، لأنه بيرجع للمزامنة العادية لما
-- مفتاح msg / preview مش موجود.

begin;

create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_member uuid;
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

  -- قناة كل عضو: نفس الحمولة، عشان العميل يقدر يشتغل بقناة واحدة
  for v_member in
    select cm.user_id from public.chat_members cm where cm.chat_id = new.chat_id
  loop
    begin
      perform realtime.send(
        jsonb_build_object(
          'chat_id', new.chat_id,
          'seq', new.seq,
          'event', tg_op,
          'sender_id', new.sender_id
        ),
        'message_changed',
        'user:' || v_member::text,
        true
      );
    exception when others then null;
    end;
  end loop;

  return null;
end;
$$;

revoke execute on function public.tg_broadcast_message() from public, anon, authenticated;

commit;

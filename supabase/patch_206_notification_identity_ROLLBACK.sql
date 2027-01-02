-- ============================================================
--  patch_206_notification_identity_ROLLBACK
-- ============================================================
-- بيرجّع `tg_broadcast_message` لجسمها الحيّ بالحرف (من
-- patch_203_live_functions_sync.sql): البث على قناة المستخدم من غير
-- sender_name/chat_title/is_group/message_id.
--
-- تحذير: بعد الرجوع، إشعار الريلتايم بيرجع يعتمد على قايمة المحادثات
-- عشان اسم المرسل — يعني عيب «الإشعار مش بيقول مين بعت» بيرجع.
-- ============================================================

begin;

CREATE OR REPLACE FUNCTION public.tg_broadcast_message()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_member uuid;
  v_full   jsonb;
begin
  v_full := jsonb_build_object(
    'chat_id', new.chat_id,
    'seq',     new.seq,
    'event',   tg_op,
    'msg',     to_jsonb(new)
  );

  if octet_length(v_full::text) > 6000 then
    v_full := jsonb_build_object(
      'chat_id',   new.chat_id,
      'seq',       new.seq,
      'event',     tg_op,
      'sender_id', new.sender_id,
      'truncated', true
    );
  end if;

  begin
    perform realtime.send(
      v_full,
      'message_changed',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;

  for v_member in
    select cm.user_id from public.chat_members cm where cm.chat_id = new.chat_id
  loop
    begin
      perform realtime.send(
        jsonb_build_object('chat_id', new.chat_id, 'seq', new.seq, 'event', tg_op, 'sender_id', new.sender_id),
        'message_changed',
        'user:' || v_member::text,
        true
      );
    exception when others then null;
    end;
  end loop;

  return null;
end;
$function$;
revoke all on function public.tg_broadcast_message() from public, anon, authenticated, service_role;

commit;

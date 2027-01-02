-- ============================================================
--  patch_206 — هوية المرسل في بث الإشعار
-- ============================================================
-- التاريخ: 2027-01-02
--
-- المشكلة (شكوى عبدالله ٣٠ ديسمبر، بند «الإشعار مش بيقول مين اللي بعت»):
--   قناة المستخدم `user:<uid>` كانت بتبعت {chat_id, seq, event, sender_id}
--   وبس. يعني التطبيق وقت الإشعار **مالوش أي مصدر لاسم المرسل** غير قايمة
--   المحادثات اللي في الذاكرة. ولو المحادثة لسه ما اتحمّلتش (أول رسالة من
--   شخص جديد، أو التطبيق لسه صاحي بعد ما العملية اتقتلت، أو `loadChats`
--   فشلت على نت وحش) الاسم يطلع فاضي، والعنوان يقع على اسم التطبيق —
--   بالحرف: «Kokly» بدل اسم اللي بعت.
--
-- الحل: البث بيحمل الهوية معاه: sender_name، chat_title، is_group،
--   وmessage_id (مفتاح منع التكرار بين مسار الريلتايم ومسار البوش).
--   الاسم بيتقري مرة واحدة لكل رسالة، مش لكل مستلم.
--
-- الأساس: الجسم الحيّ بالحرف من patch_203_live_functions_sync.sql (اللي
--   اتجمّع من pg_get_functiondef على البرودكشن). يعني تطبيق الباتش ده
--   **مش بيرجّع** أي حاجة اتعملت في الحيّ، وبيضيف الحقول الجديدة بس.
--
-- الأمان: القناة خاصة (private = true) وRLS على realtime.messages بتسمح
--   بالاستقبال لأعضاء المحادثة بس. اسم المرسل واسم المحادثة حاجات العضو
--   شايفها أصلًا في الشاشة، ومفيش نص رسالة زيادة بيتحرّك على الشبكة.
--
-- الرجوع: patch_206_notification_identity_ROLLBACK.sql (نفس الجسم الحيّ).
--
-- التحقق بعد التطبيق (شغّله من حسابين في نفس المحادثة):
--   1) رسالة جديدة: الحدث على `user:<uid>` فيه sender_name وchat_title
--      وis_group وmessage_id، غير chat_id/seq/event/sender_id.
--   2) رسالة في جروب: is_group = true وchat_title = عنوان الجروب.
--   3) رسالة في محادثة فردية: is_group = false وchat_title فاضي.
--   4) رسالة من حساب ليه display_name فاضي: sender_name = username.
--   5) الشكل القديم لسه مقروء: أي عميل قديم بيتجاهل المفاتيح الزيادة.
-- ============================================================

begin;

create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_member      uuid;
  v_full        jsonb;
  v_sender_name text;
  v_chat_title  text;
  v_is_group    boolean;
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

  -- هوية المرسل مرة واحدة لكل رسالة (مش لكل مستلم في اللوب).
  -- نفس ترتيب الأسماء اللي في دالة push: display_name، وإلا username.
  select coalesce(
           nullif(btrim(coalesce(p.display_name, '')), ''),
           nullif(btrim(coalesce(p.username, '')), '')
         )
    into v_sender_name
    from public.profiles p
   where p.id = new.sender_id;

  select c.type = 'group',
         case when c.type = 'group' then nullif(btrim(coalesce(c.title, '')), '') end
    into v_is_group, v_chat_title
    from public.chats c
   where c.id = new.chat_id;

  v_is_group   := coalesce(v_is_group, false);
  v_chat_title := nullif(btrim(coalesce(v_chat_title, '')), '');

  for v_member in
    select cm.user_id from public.chat_members cm where cm.chat_id = new.chat_id
  loop
    begin
      perform realtime.send(
        jsonb_build_object(
          'chat_id',     new.chat_id,
          'seq',         new.seq,
          'event',       tg_op,
          'sender_id',   new.sender_id,
          'message_id',  new.id,
          'sender_name', v_sender_name,
          'chat_title',  v_chat_title,
          'is_group',    v_is_group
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
$function$;

revoke all on function public.tg_broadcast_message() from public, anon, authenticated, service_role;

commit;

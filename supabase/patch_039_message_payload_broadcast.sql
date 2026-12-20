-- patch_039_message_payload_broadcast.sql
-- البث بيحمل الرسالة نفسها: صف كامل على قناة المحادثة، ومعاينة قصيرة على
-- قناة المستخدم. النتيجة إن العميل مش محتاج يقرا من الجدول بعد أي رسالة —
-- لا وهو فاتح الشات، ولا وهو بيعرض إشعار.
--
-- **الملف ده بيشمل patch_038** (البث بحمولة كاملة على قناة المحادثة). لو
-- الاتنين لسه ما اتطبقوش، ده يكفي لوحده. لو 038 اتطبق، ده بيستبدل الدالة
-- بنسختها النهائية.
--
-- قبل:
--   * قناة المحادثة: {chat_id, seq, event, sender_id}
--     → العميل يعمل GET للصف بعد كل رسالة (ترويسات ~1 كيلوبايت).
--   * قناة المستخدم: {chat_id, seq, event, sender_id}
--     → مسار الإشعار المحلي يعمل GET للصف قبل ما يعرض الإشعار.
--
-- بعد:
--   * قناة المحادثة: نفس الحقول + `msg` (صف الرسالة كامل بأسماء أعمدة REST).
--   * قناة المستخدم: نفس الحقول + `message_id` + `preview` (أول 160 حرف من
--     النص، أو فاضي لرسالة ميديا). الحمولة تكبر ~180 بايت، ومقابلها بتشيل
--     قراءة ~1.4 كيلوبايت لكل إشعار.
--
-- اللي **مش** بيتغيّر:
--   * اسم الحدث 'message_changed' وحقول chat_id/seq/event/sender_id.
--   * التريجرات (messages_broadcast_insert / messages_broadcast_update).
--   * أي عميل قديم: بيتجاهل المفاتيح الجديدة ويكمل بالقراءة زي ما هو.
--
-- الأمان: القناتين خاصتين (private = true)، والـ RLS على realtime.messages
-- بتسمح بالاستقبال لأعضاء المحادثة بس. المعاينة نص من نفس الرسالة اللي
-- العضو مسموح له يقراها بالـSELECT.
--
-- الحجم: حمولة قناة المحادثة لو عدّت 6000 بايت (octet_length، مش عدد حروف) بترجع مختصرة + truncated،
-- والعميل يعمل القراءة العادية. المعاينة على قناة المستخدم محدودة بـ160
-- حرف، فحجمها ثابت تقريبًا مهما كانت الرسالة طويلة.

begin;

create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_thin   jsonb;
  v_full   jsonb;
  v_member uuid;
begin
  -- قناة المستخدم: إشارة + معاينة قصيرة. دي اللي بيتبني منها الإشعار.
  v_thin := jsonb_build_object(
    'chat_id',    new.chat_id,
    'seq',        new.seq,
    'event',      tg_op,
    'sender_id',  new.sender_id,
    'message_id', new.id,
    'preview',    left(coalesce(new.content, ''), 160)
  );

  -- قناة المحادثة: نفس الحقول الأساسية + الصف كامل (من غير تكرار المعاينة).
  v_full := jsonb_build_object(
    'chat_id',   new.chat_id,
    'seq',       new.seq,
    'event',     tg_op,
    'sender_id', new.sender_id,
    'msg', jsonb_build_object(
      'id',            new.id,
      'chat_id',       new.chat_id,
      'seq',           new.seq,
      'sender_id',     new.sender_id,
      'content',       new.content,
      'type',          new.type,
      'created_at',    new.created_at,
      'edited_at',     new.edited_at,
      'deleted_at',    new.deleted_at,
      'revision',      new.revision,
      'reply_to',      new.reply_to,
      'metadata',      new.metadata,
      'client_msg_id', new.client_msg_id
    )
  );

  -- octet_length مش length: length بتعدّ حروف، والحرف العربي بياخد بايتين
  -- في UTF-8، فرسالة 4000 حرف عربي = ~8000 بايت. الحد هنا على البايتات
  -- اللي بتسافر على الشبكة فعلاً.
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
        v_thin,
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

-- للتحقق بعد التطبيق:
--   1) من حساب تاني في نفس المحادثة: حدث chat:<id> فيه msg كامل، وحدث
--      user:<uid> فيه message_id وpreview ومن غير msg.
--   2) رسالة 7000 حرف: chat:<id> بقى truncated = true، وuser:<uid> لسه
--      معاه preview أول 160 حرف.
--   3) تعديل/حذف: الحدث UPDATE، وفيه edited_at أو deleted_at.
--   4) التطبيق: رسالة جديدة والتطبيق على قايمة المحادثات → الإشعار يظهر
--      بنفس الاسم والنص زي قبل، ومن غير طلب على جدول messages.

-- ============================================================
--  patch_084 — الإشعار لكل رسالة، من غير فلتر last_seen_at
--
--  المشكلة: تريجر messages_push_webhook كان بيكتب صف في
--  notification_outbox بشرط (p.last_seen_at < now() - interval '1 minute').
--  يعني أي مستلم فاتح التطبيق أو اتشاف آخر دقيقة، مفيش صف ليه في الـoutbox،
--  ومفيش إشعار. والرسالة كانت بتتبعت بعد كده عن طريق retry_push() اللي شغال
--  كل 5 دقايق بس — ده اللي كان بيعمل تأخير من 0 لـ5 دقايق (متقاس: 17.7 ثانية،
--  258 ثانية، 198 ثانية لثلاث رسايل).
--
--  الحل: نشيل شرط last_seen من التريجر خالص. كل رسالة بتتكتب لكل عضو عنده
--  توكن، والديسباتشر بيبعت. كتم المحادثة (muted_until) بيفضل زي ما هو لأنه
--  اختيار المستخدم مش تقدير على حالته.
--
--  إسكات الإشعار وقت إن المستخدم فاتح نفس المحادثة بقى مسؤولية التطبيق
--  (notification_service)، مش الداتابيز.
--
--  بعد الباتش: الصف بيتكتب فورًا، وrun_notification_outbox() (كل دقيقة)
--  بيبعته. لو عايزين أقل من كده، بيناوبت في التريجر نفسه
--  (perform dispatch_notification_outbox(50)) — ده patch منفصل.
-- ============================================================

create or replace function public.tg_push_on_message()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
begin
  if new.deleted_at is not null or new.type = 'system' then
    return new;
  end if;

  insert into public.notification_outbox (message_id, user_id, chat_id)
  select new.id, cm.user_id, new.chat_id
    from public.chat_members cm
    join public.device_tokens dt on dt.user_id = cm.user_id
   where cm.chat_id = new.chat_id
     and cm.user_id <> new.sender_id
     and (cm.muted_until is null or cm.muted_until < now())
  on conflict (message_id, user_id) do nothing;

  return new;
end;
$$;

-- ============================================================
--  patch_085 — إرسال الإشعار في نفس لحظة الرسالة، مش على دورة الكرون
--
--  بعد patch_084 بقى كل مستلم ليه صف في notification_outbox فورًا، بس
--  الإرسال الفعلي كان مستني run_notification_outbox() اللي شغال كل دقيقة
--  (أقل مدة ممكنة في pg_cron = دقيقة). القياس بعد patch_084:
--  الرسالة اتكتبت 08:51:09.84 واتنفذت 08:52:01.37 = 51.5 ثانية انتظار.
--
--  الحل: التريجر نفسه بينادي dispatch_notification_outbox(50) بعد ما يكتب
--  الصفوف. الدالة بتعمل net.http_post (طابور، مش اتصال شبكة متزامن)، فالتكلفة
--  على معاملة الإدخال أجزاء من المللي ثانية، والتأخير بيبقى ~1 ثانية.
--  الـoutbox بيفضل موجود كشبكة أمان: run_notification_outbox كل دقيقة
--  و retry_push كل 5 دقايق بيكملوا أي صف فشل.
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

  -- إرسال فوري بدل ما نستنى دورة الكرون (دقيقة كاملة).
  -- لو الإعدادات ناقصة أو الشبكة وقعت، الدالة بترجع 0 من غير ما ترمي استثناء،
  -- وحفظ الرسالة نفسه مايتأثرش.
  begin
    perform public.dispatch_notification_outbox(50);
  exception when others then
    null; -- الإشعار تحسين، مش شرط لحفظ الرسالة
  end;

  return new;
end;
$$;

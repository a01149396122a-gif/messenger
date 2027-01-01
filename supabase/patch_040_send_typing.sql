-- 040: دالة send_typing — «بيكتب» مش بيظهر خالص من غيرها
--
-- العميل بينادي rpc('send_typing', {p_chat}) من patch_051 في التعليق،
-- ومفيش أي ملف في supabase/ بيعرّفها. النتيجة: النداء بيرجع 404 وبيتبلع
-- في catch، فمفيش حدث typing بيتبعت أصلًا، والمؤشر عند الطرف التاني
-- ما بيظهرش أبدًا.
--
-- الإرسال من الكلاينت مش ممكن: realtime.messages بيسيب البث بس لما
-- extension = 'broadcast'، والسياسة مسدودة على غير كده. فالسيرفر هو اللي
-- بيبعت الحدث على قناة المحادثة بنفس الشكل اللي العميل بيسمعه:
--   event = 'typing', payload = {user_id, chat_id, at}

create or replace function public.send_typing(p_chat uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return;
  end if;

  -- العضوية شرط: منع أي حد يبعت «بيكتب» في محادثة مش بتاعته.
  if not exists (
    select 1 from public.chat_members cm
    where cm.chat_id = p_chat and cm.user_id = v_uid
  ) then
    return;
  end if;

  begin
    perform realtime.send(
      jsonb_build_object(
        'user_id', v_uid,
        'chat_id', p_chat,
        'at', now()
      ),
      'typing',
      'chat:' || p_chat::text,
      true
    );
  exception when others then
    -- المؤشر مش حرج: فشل البث ما بيكسرش أي حاجة.
    null;
  end;
end;
$$;

revoke execute on function public.send_typing(uuid) from public, anon;
grant execute on function public.send_typing(uuid) to authenticated;

-- للتحقق بعد التطبيق:
--   select proname from pg_proc where proname = 'send_typing';

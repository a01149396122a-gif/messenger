-- patch_127: مزامنة `toggle_reaction` مع النسخة الحية بعد patch_126
--
-- المشكلة: `patch_126_reaction_untoggle.sql` كتب الدالة من `patch_015`، لكن
-- النسخة الشغالة على الإنتاج مش `patch_015` بالحرف. الحيّة فيها حارس حد سرعة
-- لكل مستخدم مش موجود في أي ملف في الريبو:
--
--   if not private.bump_rate('react:' || v_me::text, 120, interval '1 minute') then
--     raise exception 'too many requests' using errcode = '53400';
--   end if;
--
-- تشغيل patch_126 زي ما هو على قاعدة جديدة بيطلّع دالة من غير الحد ده. وده
-- مش تنظير: أول تطبيق لـpatch_126 على الإنتاج كان هيسقط الحارس لولا إن
-- اتشال بالمراجعة. نفس نوع الانحراف اللي patch_122 وثّقه لحد سرعة الرسايل.
--
-- الملف ده هو `pg_get_functiondef` للنسخة الحية بعد patch_126 (١٥٤٨ حرف،
-- فيها فرع الإلغاء وحارس الحد). تشغيله على الإنتاج no-op تام، والغرض إن
-- الريبو يعيد إنتاج اللي شغال فعلًا.
--
-- ⚠️ متغيّرش الجسم ده عشان «يتظبط»: ده المصدر الحقيقي. أي تعديل على السلوك
-- يبقى patch جديد فوقه.

create or replace function public.toggle_reaction(p_message uuid, p_emoji text)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me       uuid := (select auth.uid());
  v_chat     uuid;
  v_emoji    text := nullif(btrim(coalesce(p_emoji, '')), '');
  v_existing text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if not private.bump_rate('react:' || v_me::text, 120, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  select chat_id into v_chat
    from public.messages
   where id = p_message and deleted_at is null;
  if v_chat is null then raise exception 'الرسالة مش موجودة'; end if;

  if not exists (select 1 from public.chat_members where chat_id = v_chat and user_id = v_me) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  if v_emoji is null then
    delete from public.message_reactions where message_id = p_message and user_id = v_me;
    return null;
  end if;

  if char_length(v_emoji) > 16 then raise exception 'إيموجي طويل'; end if;

  select emoji into v_existing
    from public.message_reactions
   where message_id = p_message and user_id = v_me;

  -- نفس الإيموجي تاني = إزالة التفاعل.
  if v_existing = v_emoji then
    delete from public.message_reactions where message_id = p_message and user_id = v_me;
    return null;
  end if;

  insert into public.message_reactions (message_id, user_id, emoji)
  values (p_message, v_me, v_emoji)
  on conflict (message_id, user_id)
  do update set emoji = excluded.emoji, created_at = now();

  return v_emoji;
end;
$$;

revoke execute on function public.toggle_reaction(uuid, text) from public, anon;
grant  execute on function public.toggle_reaction(uuid, text) to authenticated;

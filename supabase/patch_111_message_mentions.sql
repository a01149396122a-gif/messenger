-- ============================================================
--  patch_111_message_mentions.sql
--  المنشن (@username): الإشعار بيوصل للمذكور حتى لو كاتم المحادثة.
--
--  الوضع قبل الباتش: مفيش أي دعم للمنشن — لا في الكتابة ولا في العرض ولا
--  في الإشعارات. المذكور ما كانش بيفرق عن أي عضو تاني، ولو كاتم المحادثة
--  كان ما بيوصلهوش حاجة أصلًا.
--
--  القرار هنا: المنشن بيتقرا من نص الرسالة نفسه (مش من metadata العميل)
--  لأن النص هو اللي بيتعرض فعلًا؛ أي حد يكتب @username لعضو موجود في
--  المحادثة يبقى ذكره. الأسماء بتتحل من profiles.username (lowercase).
--
--  اللي بيعمله الباتش:
--   ١) message_mentions(chat, text): بترجّع ids الأعضاء المذكورين.
--   ٢) tg_push_on_message: بيكتب صف في notification_outbox للمذكور حتى لو
--      muted_until في المستقبل (نفس سلوك واتساب).
--
--  آمن يتشغّل أكتر من مرة.
-- ============================================================
begin;

create or replace function public.message_mentions(p_chat uuid, p_text text)
returns uuid[]
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(array_agg(distinct cm.user_id), '{}'::uuid[])
    from regexp_matches(coalesce(p_text, ''), '(?<![\w@])@([A-Za-z0-9_]{2,32})', 'g') as m(token)
    join public.profiles p
      on lower(p.username) = lower(m.token[1])
    join public.chat_members cm
      on cm.chat_id = p_chat
     and cm.user_id = p.id;
$$;

revoke execute on function public.message_mentions(uuid, text) from public, anon;
grant  execute on function public.message_mentions(uuid, text) to authenticated;

-- الأساس: patch_086_rls_initplan_and_outbox_cap. التغيير الوحيد هو شرط
-- الكتم: المذكور بياخد صف في الـoutbox حتى لو كاتم.
create or replace function public.tg_push_on_message()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_mentions uuid[];
begin
  if new.deleted_at is not null or new.type = 'system' then
    return new;
  end if;

  v_mentions := public.message_mentions(new.chat_id, new.content);

  insert into public.notification_outbox (message_id, user_id, chat_id)
  select new.id, cm.user_id, new.chat_id
    from public.chat_members cm
    join public.device_tokens dt on dt.user_id = cm.user_id
   where cm.chat_id = new.chat_id
     and cm.user_id <> new.sender_id
     and (
       cm.muted_until is null
       or cm.muted_until < now()
       or cm.user_id = any (v_mentions)  -- المذكور بيتنبّه حتى لو كاتم
     )
  on conflict (message_id, user_id) do nothing;

  begin
    perform public.dispatch_notification_outbox(5);
  exception when others then null;
  end;

  return new;
end;
$function$;

commit;

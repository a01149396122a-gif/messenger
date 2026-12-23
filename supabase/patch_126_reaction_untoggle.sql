-- ⚠️ الجسم ده ناقص حارس حد السرعة اللي على الإنتاج. `patch_127_reaction_rate_limit_sync.sql`
-- هو النسخة الحيّة الكاملة، وبيتشغّل بعد ده. متشغّلش 126 لوحده على قاعدة جديدة.
-- patch_126_reaction_untoggle.sql
-- التفاعل كان بيتحط ومش بيتشال: toggle_reaction (patch_015) بيعمل upsert على
-- نفس الصف، ومكانش بيحذف غير لما p_emoji تيجي null — والواجهة عمرها ما بعتت
-- null، فدوسة تانية على نفس الإيموجي كانت بتعيد كتابته زي ما هو.
-- التعديل: لو الإيموجي اللي جاي هو نفسه المسجّل ليّ، امسح الصف وارجع null.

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

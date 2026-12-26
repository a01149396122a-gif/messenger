-- ============================================================
-- patch_160_saved_chat.sql
--
-- «الرسائل المحفوظة»: محادثة مع نفسك.
--
-- العميل كان بينشئها بـ`create_group_chat(title, [me])`، والدالة دي بتشيل
-- المنشئ من القايمة وبتطلب عضو واحد على الأقل بعده — فبترجع
-- `P0001 at least one member` (٤٠٠)، والمحفوظات ما بتتعملش خالص.
--
-- الحل: دالة مستقلة، **من غير أي تغيير في `create_group_chat`**. الدالة دي
-- بتعمل جروب بعضو واحد (أنا، owner) وبترجّع الموجود لو كان فيه واحد بنفس
-- العنوان والعضوية، فمفيش نسخ مكرّرة مع كل نداء.
-- ============================================================

create or replace function public.ensure_saved_chat()
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_title text := 'الرسائل المحفوظة';
  v_chat  uuid;
begin
  if v_me is null then
    raise exception 'not signed in';
  end if;
  if not public.is_verified() then
    raise exception 'لازم تأكد إيميلك الأول';
  end if;

  -- موجودة خلاص؟ جروب عنوانه المحفوظات وعضيته الوحيدة أنا.
  select c.id
    into v_chat
    from public.chats c
   where c.type = 'group'
     and c.title = v_title
     and exists (
       select 1 from public.chat_members m
        where m.chat_id = c.id and m.user_id = v_me
     )
     and (
       select count(*) from public.chat_members m2 where m2.chat_id = c.id
     ) = 1
   order by c.created_at
   limit 1;

  if v_chat is not null then
    return v_chat;
  end if;

  insert into public.chats (type, title, created_by, last_message_at)
  values ('group', v_title, v_me, now())
  returning id into v_chat;

  insert into public.chat_members (chat_id, user_id, role)
  values (v_chat, v_me, 'owner');

  return v_chat;
end;
$$;

revoke execute on function public.ensure_saved_chat() from public, anon;
grant  execute on function public.ensure_saved_chat() to authenticated;

comment on function public.ensure_saved_chat() is
  'محادثة «الرسائل المحفوظة» للمستخدم الحالي (جروب بعضو واحد)، بتنشئها مرة واحدة وبترجّعها بعد كده.';

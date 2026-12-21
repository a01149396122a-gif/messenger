-- ============================================================
--  patch_107_group_system_messages.sql
--  رسايل نظام للمجموعات.
--
--  المشكلة: جدول الرسايل بيدعم type='system' والتطبيق بيرسمه، بس مسارات
--  المجموعات ما بتكتبش ولا رسالة. النتيجة إن عضو يتضاف أو يتشال أو دوره
--  يتغيّر أو اسم المجموعة يتغيّر، ومفيش أي سطر في المحادثة يقول كده.
--
--  الحل: دالة واحدة بتكتب الرسالة النظامية (نفس نمط set_chat_disappearing
--  في patch_086: set_config('app.system_message','on') جوه SECURITY DEFINER
--  عشان الحارس tg_guard_message_insert يقبلها، والمفتاح ده العميل ما يقدرش
--  يضبطه)، وبعدها الدوال الموجودة بتنادي عليها.
--
--  الدوال تحت مبنية على آخر نسخة موجودة منها:
--    add_chat_member    → patch_020_invite_wall (بوابة الدعوة)
--    set_member_role    → patch_001_security
--    remove_chat_member → patch_001_security
--  التغيير الوحيد فيها سطر الرسالة النظامية؛ مفيش قاعدة اتشالت.
--
--  آمن يتشغّل أكتر من مرة.
-- ============================================================
begin;

-- اسم العضو كما بيتعرض: display_name، وإلا username، وإلا كلمة عامة.
create or replace function public.group_member_name(p_user uuid)
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
           nullif(trim(p.display_name), ''),
           nullif(trim(p.username), ''),
           'عضو'
         )
    from public.profiles p
   where p.id = p_user;
$$;

revoke execute on function public.group_member_name(uuid) from public, anon, authenticated;

-- كتابة رسالة نظام في محادثة. الفشل ما بيكسرش العملية الأصلية:
-- الإضافة أو الإزالة لازم تنجح حتى لو الرسالة نفسها ما اتكتبتش.
create or replace function public.post_group_system_message(
  p_chat  uuid,
  p_actor uuid,
  p_text  text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_chat is null or p_actor is null then
    return;
  end if;
  if coalesce(trim(p_text), '') = '' then
    return;
  end if;

  perform set_config('app.system_message', 'on', true);
  insert into public.messages (chat_id, sender_id, content, type)
  values (p_chat, p_actor, left(trim(p_text), 4000), 'system');
  perform set_config('app.system_message', 'off', true);
exception when others then
  perform set_config('app.system_message', 'off', true);
  raise warning 'group system message failed for chat %: %', p_chat, sqlerrm;
end;
$$;

-- العميل ما بينادي على الدالة دي مباشرة: بتتنادى من الدوال التانية بس.
revoke execute on function public.post_group_system_message(uuid, uuid, text)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- ١) إضافة عضو: «أضاف فلان»   (الأساس: patch_020_invite_wall)
-- ------------------------------------------------------------
create or replace function public.add_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_type text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  select type into v_type from public.chats where id = p_chat for update;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;
  if v_type is distinct from 'group' then raise exception 'groups only'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'user not found';
  end if;
  if (select count(*) from public.chat_members where chat_id = p_chat) >= 50 then
    raise exception 'chat is full';
  end if;

  insert into public.chat_members (chat_id, user_id, role)
  values (p_chat, p_user, 'member')
  on conflict do nothing;

  if found then
    perform public.post_group_system_message(
      p_chat,
      v_me,
      'أضاف ' || public.group_member_name(p_user)
    );
  end if;
end;
$$;

revoke execute on function public.add_chat_member(uuid, uuid) from public, anon;
grant  execute on function public.add_chat_member(uuid, uuid) to authenticated;

-- ------------------------------------------------------------
-- ٢) تغيير دور: «خلّى فلان أدمن/عضو/قارئ»   (الأساس: patch_001_security)
-- ------------------------------------------------------------
create or replace function public.set_member_role(p_chat uuid, p_user uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me         uuid := (select auth.uid());
  v_my_role    text;
  v_their_role text;
  v_type       text;
  v_label      text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if p_role is null or p_role not in ('owner', 'admin', 'member', 'reader') then
    raise exception 'bad role';
  end if;

  v_my_role := public.chat_role(p_chat);
  if v_my_role is null or v_my_role not in ('owner', 'admin') then
    raise exception 'admins only';
  end if;

  select type into v_type from public.chats where id = p_chat;
  if v_type is distinct from 'group' then raise exception 'groups only'; end if;

  if p_user = v_me then raise exception 'cannot change your own role'; end if;

  select role into v_their_role
    from public.chat_members where chat_id = p_chat and user_id = p_user;
  if v_their_role is null then raise exception 'not a member'; end if;
  if v_their_role = 'owner' then raise exception 'cannot change an owner'; end if;

  if v_my_role = 'admin' and (p_role in ('owner', 'admin') or v_their_role = 'admin') then
    raise exception 'only the owner can do that';
  end if;

  -- مفيش تغيير فعلي: مفيش رسالة
  if v_their_role = p_role then
    return;
  end if;

  update public.chat_members set role = p_role
   where chat_id = p_chat and user_id = p_user;

  v_label := case p_role
    when 'owner'  then 'مالك المجموعة'
    when 'admin'  then 'أدمن'
    when 'reader' then 'قارئ'
    else 'عضو'
  end;

  perform public.post_group_system_message(
    p_chat,
    v_me,
    'خلّى ' || public.group_member_name(p_user) || ' ' || v_label
  );
end;
$$;

revoke execute on function public.set_member_role(uuid, uuid, text) from public, anon;
grant  execute on function public.set_member_role(uuid, uuid, text) to authenticated;

-- ------------------------------------------------------------
-- ٣) إزالة عضو أو خروج   (الأساس: patch_001_security)
-- ------------------------------------------------------------
create or replace function public.remove_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me         uuid := (select auth.uid());
  v_my_role    text;
  v_their_role text;
  v_type       text;
begin
  if v_me is null then raise exception 'not signed in'; end if;

  v_my_role := public.chat_role(p_chat);
  if v_my_role is null then raise exception 'not a member'; end if;

  select type into v_type from public.chats where id = p_chat;
  if v_type is distinct from 'group' then raise exception 'groups only'; end if;

  select role into v_their_role
    from public.chat_members where chat_id = p_chat and user_id = p_user;
  if v_their_role is null then return; end if;

  if p_user = v_me then
    if v_my_role = 'owner' and not exists (
      select 1 from public.chat_members
       where chat_id = p_chat and role = 'owner' and user_id <> v_me
    ) then
      raise exception 'transfer ownership first';
    end if;
  else
    if v_my_role not in ('owner', 'admin') then raise exception 'admins only'; end if;
    if v_their_role = 'owner' then raise exception 'cannot remove an owner'; end if;
    if v_my_role = 'admin' and v_their_role = 'admin' then
      raise exception 'only an owner can remove an admin';
    end if;
  end if;

  delete from public.chat_members where chat_id = p_chat and user_id = p_user;

  perform public.post_group_system_message(
    p_chat,
    v_me,
    case when p_user = v_me
         then 'خرج من المجموعة'
         else 'شال ' || public.group_member_name(p_user)
    end
  );
end;
$$;

revoke execute on function public.remove_chat_member(uuid, uuid) from public, anon;
grant  execute on function public.remove_chat_member(uuid, uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) تغيير اسم المجموعة.
--    مفيش دالة للاسم — العميل بيعمل update على chats.title مباشرة، فالتريجر
--    ده هو المكان الوحيد اللي بيمسك التغيير مهما كان مصدره.
-- ------------------------------------------------------------
create or replace function public.tg_group_title_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_actor uuid := (select auth.uid());
begin
  if new.type <> 'group' then return new; end if;
  if new.title is not distinct from old.title then return new; end if;
  if coalesce(trim(new.title), '') = '' then return new; end if;
  if v_actor is null then return new; end if;

  perform public.post_group_system_message(
    new.id,
    v_actor,
    'غيّر اسم المجموعة لـ «' || left(trim(new.title), 80) || '»'
  );
  return new;
end;
$$;

revoke execute on function public.tg_group_title_message() from public, anon, authenticated;

drop trigger if exists group_title_message on public.chats;
create trigger group_title_message
  after update of title on public.chats
  for each row execute function public.tg_group_title_message();

commit;

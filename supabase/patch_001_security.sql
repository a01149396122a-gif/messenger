-- ============================================================
--  patch_001_security.sql
--  شغّله في SQL Editor بعد schema.sql ثم push_webhook.sql (بالترتيب ده).
--  آمن يتشغّل أكتر من مرة.
--
--  بيعمل:
--   1) grants صريحة: revoke all ثم grant للي لازم بس (من غير ما تعتمد على الافتراضي)
--   2) إصلاح remove_chat_member (ثغرة NULL) + set_member_role + add_chat_member + create_direct_chat
--   3) الحذف الناعم بيمسح النص، والسيرفر هو اللي بيحط edited_at / deleted_at
--   4) rate limit للرسايل + مفيش رسايل system من التطبيق
--   5) توكنات الإشعارات عن طريق RPC (منع إن نفس التوكن يفضل على حسابين)
--   6) البروفايل بيتعمل من تريجر على auth.users  <-- بيغيّر الـ signup في التطبيق (شوف تحت)
--   7) الإشعارات: بنبعت message_id بس + جدول push_sent لمنع التكرار
--
--  تنبيه للتطبيق: بعد الباتش ده امسح createProfile() واعمل signUp كده:
--     supabase.auth.signUp(email: ..., password: ...,
--        data: {'username': username, 'display_name': displayName});
-- ============================================================

-- ------------------------------------------------------------
-- 0) جداول وفهارس مساعدة
-- ------------------------------------------------------------
create table if not exists public.push_sent (
  message_id uuid primary key references public.messages (id) on delete cascade,
  sent_at    timestamptz not null default now()
);
alter table public.push_sent enable row level security;

create index if not exists messages_sender_time_idx
  on public.messages (sender_id, created_at desc);

-- ------------------------------------------------------------
-- 1) rate limit: أقصى 15 رسالة كل 10 ثواني لكل مستخدم
--    الاسم بيبدأ بـ a عشان يشتغل قبل messages_set_seq (التريجرات بترتّب أبجديًا)
-- ------------------------------------------------------------
create or replace function public.tg_message_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if (select count(*) from public.messages
       where sender_id = new.sender_id
         and created_at > now() - interval '10 seconds') >= 15 then
    raise exception 'slow down';
  end if;
  return new;
end;
$$;

drop trigger if exists messages_a_rate_limit on public.messages;
create trigger messages_a_rate_limit
  before insert on public.messages
  for each row execute function public.tg_message_rate_limit();

-- ------------------------------------------------------------
-- 2) حماية تعديل الرسايل
--    - أعمدة ثابتة: id / chat_id / sender_id / seq / created_at / type
--    - الكاتب بس يعدّل النص، والسيرفر يحط edited_at
--    - الحذف: السيرفر يحط deleted_at ويمسح النص (المحتوى ما يفضلش مقروء)
--    - آخر رسالة في المحادثة: last_message_text بيتحدّث مع التعديل/الحذف
-- ------------------------------------------------------------
create or replace function public.tg_guard_message_update()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if new.id <> old.id
     or new.chat_id <> old.chat_id
     or new.sender_id <> old.sender_id
     or new.seq <> old.seq
     or new.created_at <> old.created_at
     or new.type <> old.type then
    raise exception 'immutable column';
  end if;

  if old.deleted_at is not null then
    raise exception 'message already deleted';
  end if;

  if new.content is distinct from old.content then
    if v_me is not null and old.sender_id <> v_me then
      raise exception 'only the author can edit';
    end if;
    new.edited_at := now();
  else
    new.edited_at := old.edited_at;
  end if;

  if new.deleted_at is not null then
    new.deleted_at := now();
    new.content := '—';
    new.edited_at := old.edited_at;
  end if;

  if new.content is distinct from old.content or new.deleted_at is not null then
    update public.chats
       set last_message_text = case
             when new.deleted_at is not null then 'رسالة محذوفة'
             else left(new.content, 140)
           end
     where id = new.chat_id and seq = new.seq;
  end if;

  return new;
end;
$$;

drop policy if exists messages_update_own on public.messages;
create policy messages_update_own on public.messages
  for update to authenticated
  using (
    sender_id = (select auth.uid())
    and deleted_at is null
    and public.chat_can_write(chat_id)
  )
  with check (sender_id = (select auth.uid()));

-- ------------------------------------------------------------
-- 3) دوال إدارة المحادثات (بعد الإصلاح)
-- ------------------------------------------------------------

-- فردية: من غير owner، ومن غير race على الـ direct_key
create or replace function public.create_direct_chat(p_other uuid)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_key  text;
  v_chat uuid;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if p_other is null or p_other = v_me then raise exception 'invalid peer'; end if;
  if not exists (select 1 from public.profiles where id = p_other) then
    raise exception 'user not found';
  end if;

  v_key := least(v_me::text, p_other::text) || '|' || greatest(v_me::text, p_other::text);

  insert into public.chats (type, direct_key, created_by)
  values ('direct', v_key, v_me)
  on conflict (direct_key) do nothing
  returning id into v_chat;

  if v_chat is null then
    select id into v_chat from public.chats where direct_key = v_key;
    return v_chat;
  end if;

  insert into public.chat_members (chat_id, user_id, role)
  values (v_chat, v_me, 'member'), (v_chat, p_other, 'member');

  return v_chat;
end;
$$;

-- مجموعة: أقصى 50 عضو، والأعضاء لازم يكون ليهم بروفايل
create or replace function public.create_group_chat(p_title text, p_members uuid[])
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_chat uuid;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'title required'; end if;
  if array_length(p_members, 1) is null then raise exception 'at least one member'; end if;
  if array_length(p_members, 1) > 49 then raise exception 'too many members'; end if;

  insert into public.chats (type, title, created_by)
  values ('group', left(trim(p_title), 80), v_me)
  returning id into v_chat;

  insert into public.chat_members (chat_id, user_id, role) values (v_chat, v_me, 'owner');

  insert into public.chat_members (chat_id, user_id, role)
  select v_chat, p.id, 'member'
    from public.profiles p
   where p.id = any (p_members) and p.id <> v_me
  on conflict do nothing;

  return v_chat;
end;
$$;

create or replace function public.add_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_type text;
begin
  if (select auth.uid()) is null then raise exception 'not signed in'; end if;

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
end;
$$;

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

  -- الأدمن مايلمسش أدمن تاني، ومايرقّيش حد لأدمن/owner
  if v_my_role = 'admin' and (p_role in ('owner', 'admin') or v_their_role = 'admin') then
    raise exception 'only the owner can do that';
  end if;

  update public.chat_members set role = p_role
   where chat_id = p_chat and user_id = p_user;
end;
$$;

-- الثغرة الأصلية: v_my_role = NULL كان بيعدّي الفحص (NULL not in (...) = NULL)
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
    -- الـ owner الوحيد مايقدرش يخرج من غير ما يسلّم الملكية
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
end;
$$;

-- ------------------------------------------------------------
-- 4) توكنات الإشعارات: RPC بدل DML مباشر
-- ------------------------------------------------------------
create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'bad token';
  end if;

  -- نفس الجهاز اتسجّل قبل كده بحساب تاني: شيله من هناك
  delete from public.device_tokens where token = p_token and user_id <> v_me;

  insert into public.device_tokens (user_id, token, platform)
  values (v_me, p_token, left(coalesce(p_platform, 'android'), 20))
  on conflict (user_id, token) do update set updated_at = now();

  -- أقصى 5 أجهزة لكل مستخدم
  delete from public.device_tokens
   where user_id = v_me
     and token in (
       select token from public.device_tokens
        where user_id = v_me
        order by updated_at desc
        offset 5
     );
end;
$$;

create or replace function public.unregister_device_token(p_token text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.device_tokens
   where token = p_token and user_id = (select auth.uid());
end;
$$;

-- ------------------------------------------------------------
-- 5) البروفايل بيتعمل مع الحساب في نفس اللحظة
-- ------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    lower(trim(new.raw_user_meta_data ->> 'username')),
    trim(new.raw_user_meta_data ->> 'display_name')
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ------------------------------------------------------------
-- 6) الإشعارات: message_id بس (الدالة بتقرأ الرسالة بنفسها)
-- ------------------------------------------------------------
create or replace function public.tg_push_on_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  cfg private.push_config;
begin
  if new.deleted_at is not null or new.type = 'system' then
    return new;
  end if;

  select * into cfg from private.push_config where id;
  -- سر أقصر من 32 حرف (أو الـ placeholder) = الإشعارات مقفولة
  if cfg.url is null or cfg.url = '' or cfg.secret is null or length(cfg.secret) < 32 then
    return new;
  end if;

  perform net.http_post(
    url := cfg.url,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', cfg.secret
    ),
    body := jsonb_build_object('message_id', new.id),
    timeout_milliseconds := 5000
  );

  return new;
end;
$$;

-- find_user_by_username مش مستخدمة (التطبيق بيقرا profiles مباشرة) وكانت متاحة لـ anon
drop function if exists public.find_user_by_username(text);

-- ------------------------------------------------------------
-- 7) الصلاحيات (آخر حاجة، بعد ما كل الدوال بقت موجودة)
-- ------------------------------------------------------------
revoke all on table
  public.profiles, public.chats, public.chat_members, public.messages,
  public.device_tokens, public.activity_pings, public.push_sent, public.chat_list
  from public, anon, authenticated;

grant select on public.profiles to authenticated;
grant update (display_name, avatar_url) on public.profiles to authenticated;

grant select on public.chats        to authenticated;
grant update (title, photo_url) on public.chats to authenticated;
grant select on public.chat_members to authenticated;
grant select on public.chat_list    to authenticated;

grant select on public.messages to authenticated;
grant insert (chat_id, sender_id, content) on public.messages to authenticated;   -- type = 'text' دايمًا
grant update (content, edited_at, deleted_at) on public.messages to authenticated;

-- service_role (الـ Edge Function): بيتخطّى RLS بس لسه محتاج صلاحيات الجداول
grant select on public.messages, public.chat_members, public.chats, public.profiles to service_role;
grant select, delete on public.device_tokens to service_role;
grant select, insert on public.push_sent to service_role;

revoke execute on function
  public.tg_message_seq(),
  public.tg_guard_message_update(),
  public.tg_broadcast_message(),
  public.tg_push_on_message(),
  public.tg_message_rate_limit(),
  public.handle_new_user(),
  public.is_chat_member(uuid),
  public.chat_role(uuid),
  public.chat_can_write(uuid),
  public.chat_is_admin(uuid),
  public.create_direct_chat(uuid),
  public.create_group_chat(text, uuid[]),
  public.add_chat_member(uuid, uuid),
  public.set_member_role(uuid, uuid, text),
  public.remove_chat_member(uuid, uuid),
  public.register_device_token(text, text),
  public.unregister_device_token(text),
  public.keepalive(text)
  from public, anon, authenticated;

-- دوال الـ RLS بتتنفّذ بصلاحيات المستخدم، فلازم authenticated يقدر ينفّذها
grant execute on function
  public.is_chat_member(uuid),
  public.chat_role(uuid),
  public.chat_can_write(uuid),
  public.chat_is_admin(uuid),
  public.create_direct_chat(uuid),
  public.create_group_chat(text, uuid[]),
  public.add_chat_member(uuid, uuid),
  public.set_member_role(uuid, uuid, text),
  public.remove_chat_member(uuid, uuid),
  public.register_device_token(text, text),
  public.unregister_device_token(text)
  to authenticated;

grant execute on function public.keepalive(text) to service_role;

-- patch_020_invite_wall.sql
-- The invite wall was UI-only: a signed-up but uninvited user got a valid token and could
-- read the whole profile directory and start chats with anyone. profiles_select was `true`,
-- and create_direct_chat / create_group_chat / add_chat_member never checked is_allowed().
--
-- This gates the directory read and the three RPCs that create relationships.
-- Bodies are otherwise identical to the live definitions.

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select to authenticated
  using (public.is_allowed((select auth.uid())));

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
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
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
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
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
  if not public.is_allowed((select auth.uid())) then raise exception 'invite_required'; end if;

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

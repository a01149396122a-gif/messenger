-- rollback: patch_135_privacy_groups_add_ROLLBACK.sql
--
-- بيرجّع `add_chat_member` و`create_group_chat` لنسختهم اللي قبل الإعداد،
-- وبيشيل العمود والدالة. شغّله بس لو محتاج ترجع بالخصوصية دي.

begin;

drop function if exists public.can_add_to_group(uuid, uuid);

create or replace function public.add_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;

  if (select type from public.chats where id = p_chat) = 'direct' then
    raise exception 'المحادثة الفردية ما بتقبلش أعضاء جداد';
  end if;

  if p_user is null or not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'user not found';
  end if;
  if (select count(*) from public.chat_members where chat_id = p_chat) >= 250 then
    raise exception 'chat is full';
  end if;
  insert into public.chat_members (chat_id, user_id, role)
  values (p_chat, p_user, 'member')
  on conflict do nothing;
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
  v_m    uuid;
  v_list uuid[];
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'title required'; end if;

  select coalesce(array_agg(distinct x), '{}')
    into v_list
    from unnest(coalesce(p_members, '{}')) as x
   where x is not null and x <> v_me;

  if array_length(v_list, 1) is null or array_length(v_list, 1) < 1 then
    raise exception 'at least one member';
  end if;
  if array_length(v_list, 1) > 249 then
    raise exception 'too many members';
  end if;

  if exists (
    select 1 from unnest(v_list) as m(id)
     where not exists (select 1 from public.profiles p where p.id = m.id)
  ) then
    raise exception 'فيه عضو مش موجود';
  end if;

  insert into public.chats (type, title, created_by, last_message_at)
  values ('group', left(trim(p_title), 80), v_me, now())
  returning id into v_chat;

  insert into public.chat_members (chat_id, user_id, role) values (v_chat, v_me, 'owner');

  foreach v_m in array v_list loop
    insert into public.chat_members (chat_id, user_id, role)
    values (v_chat, v_m, 'member')
    on conflict do nothing;
  end loop;

  return v_chat;
end;
$$;

alter table public.privacy_settings
  drop constraint if exists privacy_settings_groups_add_check;
alter table public.privacy_settings
  drop column if exists groups_add;

commit;

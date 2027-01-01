-- ============================================================
-- patch_203_live_functions_sync.sql
-- ============================================================
-- التاريخ: 2027-01-01
--
-- الغرض: الدوال اللي على البرودكشن جسمها فيه منطق مش موجود في أي ملف
-- في الريبو. يعني إعادة بناء البيئة من الريبو مش هتطلع نفس البرودكشن.
-- الملف ده بيجمع الحالة الحيّة بالحرف لكل واحدة، عشان الريبو يبقى مصدر
-- حقيقة كامل.
--
-- المصدر: `pg_get_functiondef` + `pg_proc.proacl` من القاعدة الحيّة.
-- مش مكتوب باليد، ومش مبني على أي ملف قديم.
--
-- آمن على قاعدة فيها النسخة الحيّة: نفس الأجسام، نفس التوقيعات، نفس الـACL.
-- عدد الدوال: 35.
-- ============================================================

begin;


-- ------------------------------------------------------------
-- can_add_to_group
-- كان معرَّف في: patch_135_privacy_groups_add.sql
-- اللي زيادة في الحيّ: v_me uuid := (select auth.uid()); / v_adder uuid; (+8 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.can_add_to_group(p_target uuid, p_adder uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_audience text;
  v_me uuid := (select auth.uid());
  v_adder uuid;
begin
  if p_target is null or p_adder is null then
    return false;
  end if;
  if v_me is not null then
    if p_adder <> v_me then
      return false;
    end if;
    v_adder := v_me;
  else
    v_adder := p_adder;
  end if;
  if p_target = v_adder then
    return true;
  end if;
  if exists (
    select 1 from public.blocked_users b
    where (b.blocker_id = p_target and b.blocked_id = v_adder)
       or (b.blocker_id = v_adder and b.blocked_id = p_target)
  ) then
    return false;
  end if;
  select groups_add into v_audience
  from public.privacy_settings where user_id = p_target;
  if v_audience is null then
    return true;
  end if;
  return case v_audience
    when 'everyone' then true
    when 'contacts' then exists (
      select 1 from public.privacy_contacts c
      where c.owner_id = p_target and c.contact_id = v_adder
    )
    else false
  end;
end;
$function$;
revoke all on function public.can_add_to_group(p_target uuid, p_adder uuid) from public, anon, authenticated, service_role;
grant execute on function public.can_add_to_group(p_target uuid, p_adder uuid) to authenticated;

-- ------------------------------------------------------------
-- can_see_profile_field
-- كان معرَّف في: patch_060_privacy_settings.sql
-- اللي زيادة في الحيّ: viewer_audience text; / if p_field = 'last_seen' then (+6 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.can_see_profile_field(p_owner uuid, p_field text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  viewer uuid := (select auth.uid());
  audience text;
  viewer_audience text;
begin
  if viewer is null or p_owner is null or p_field is null or p_field not in
      ('last_seen', 'profile_photo', 'about', 'status') then return false; end if;
  if viewer = p_owner then return true; end if;
  if not coalesce(public.is_allowed(viewer),false) then return false; end if;
  if exists (select 1 from public.blocked_users b
      where (b.blocker_id = p_owner and b.blocked_id = viewer)
         or (b.blocker_id = viewer and b.blocked_id = p_owner)) then return false; end if;

  -- تماثل آخر ظهور: اللي مخبّي عند الناس مايشوفش عندهم.
  if p_field = 'last_seen' then
    select s.last_seen into viewer_audience
      from public.privacy_settings s where s.user_id = viewer;
    if viewer_audience is null or viewer_audience = 'nobody' then
      return false;
    elsif viewer_audience = 'contacts' then
      if not exists (select 1 from public.privacy_contacts c
                      where c.owner_id = viewer and c.contact_id = p_owner) then
        return false;
      end if;
    end if;
  end if;

  select case p_field when 'last_seen' then s.last_seen
                       when 'profile_photo' then s.profile_photo
                       when 'about' then s.about
                       when 'status' then s.status end
    into audience from public.privacy_settings s where s.user_id = p_owner;
  return case audience when 'everyone' then true when 'contacts' then exists (
    select 1 from public.privacy_contacts c where c.owner_id = p_owner and c.contact_id = viewer
  ) else false end;
end;
$function$;
revoke all on function public.can_see_profile_field(p_owner uuid, p_field text) from public, anon, authenticated, service_role;
grant execute on function public.can_see_profile_field(p_owner uuid, p_field text) to authenticated;

-- ------------------------------------------------------------
-- clear_chat
-- كان معرَّف في: patch_013_clear_and_star.sql
-- اللي زيادة في الحيّ: unread_count = 0, / last_read_at = now()
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.clear_chat(p_chat uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me  uuid := (select auth.uid());
  v_seq bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  select seq into v_seq from public.chats where id = p_chat;
  v_seq := coalesce(v_seq, 0);

  update public.chat_members
     set cleared_seq  = greatest(coalesce(cleared_seq, 0), v_seq),
         unread_count = 0,
         last_read_at = now()
   where chat_id = p_chat and user_id = v_me;

  return v_seq;
end;
$function$;
revoke all on function public.clear_chat(p_chat uuid) from public, anon, authenticated, service_role;
grant execute on function public.clear_chat(p_chat uuid) to authenticated;

-- ------------------------------------------------------------
-- create_group_chat
-- كان معرَّف في: patch_135_privacy_groups_add.sql
-- اللي زيادة في الحيّ: perform public.post_group_system_message(v_chat, auth.uid(), 'أنشأ المجموعة');
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_group_chat(p_title text, p_members uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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

  select coalesce(array_agg(m.id), '{}')
    into v_list
    from unnest(v_list) as m(id)
   where public.can_add_to_group(m.id, v_me);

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

  perform public.post_group_system_message(v_chat, auth.uid(), 'أنشأ المجموعة');

  return v_chat;
end;
$function$;
revoke all on function public.create_group_chat(p_title text, p_members uuid[]) from public, anon, authenticated, service_role;
grant execute on function public.create_group_chat(p_title text, p_members uuid[]) to authenticated;

-- ------------------------------------------------------------
-- create_invite
-- كان معرَّف في: patch_010_invite_fixes.sql
-- اللي زيادة في الحيّ: v_me uuid := (select auth.uid()); / v_code text; (+11 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_invite(p_max_uses integer DEFAULT 1, p_expires_in_days integer DEFAULT 7, p_note text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me     uuid := (select auth.uid());
  v_code   text;
  v_alpha  text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_uses   int := least(greatest(coalesce(p_max_uses, 1), 1), 50);
  v_days   int := least(greatest(coalesce(p_expires_in_days, 7), 1), 365);
  v_note   text := nullif(trim(coalesce(p_note, '')), '');
  v_tries  int := 0;
  i        int;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then
    raise exception 'محتاج كود دعوة الأول';
  end if;
  if not private.bump_rate('invite:' || v_me::text, 10, interval '1 hour') then
    perform private.raise_rate_limited(3600);
  end if;

  loop
    v_tries := v_tries + 1;
    v_code := '';
    for i in 1..8 loop
      v_code := v_code || substr(v_alpha, 1 + floor(random() * length(v_alpha))::int, 1);
    end loop;
    begin
      insert into public.invites (code_hash, created_by, expires_at, max_uses, note)
      values (
        encode(extensions.digest(v_code, 'sha256'), 'hex'),
        v_me,
        now() + make_interval(days => v_days),
        v_uses,
        v_note
      );
      return v_code;
    exception when unique_violation then
      if v_tries >= 5 then
        raise exception 'مش قادر أولّد كود، جرب تاني';
      end if;
    end;
  end loop;
end;
$function$;
revoke all on function public.create_invite(p_max_uses integer, p_expires_in_days integer, p_note text) from public, anon, authenticated, service_role;
grant execute on function public.create_invite(p_max_uses integer, p_expires_in_days integer, p_note text) to authenticated;

-- ------------------------------------------------------------
-- create_poll
-- كان معرَّف في: patch_172_polls.sql
-- اللي زيادة في الحيّ: v_client_id uuid; / v_client_id := case (+3 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_poll(p_chat uuid, p_question text, p_options text[], p_allow_multiple boolean DEFAULT false, p_hide_voters boolean DEFAULT false, p_closes_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_reply_to uuid DEFAULT NULL::uuid, p_client_msg_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me       uuid := (select auth.uid());
  v_question text := btrim(coalesce(p_question, ''));
  v_opts     text[] := '{}'::text[];
  v_raw      text;
  v_clean    text;
  v_i        int;
  v_poll     uuid := gen_random_uuid();
  v_msg      public.messages%rowtype;
  v_client_id uuid;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required' using errcode = '28000';
  end if;
  if not public.is_verified() then
    raise exception 'email not verified' using errcode = '28000';
  end if;
  if p_chat is null then
    raise exception 'chat required' using errcode = '22023';
  end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'not a member' using errcode = '42501';
  end if;
  if not public.chat_can_write(p_chat) then
    raise exception 'not allowed to write' using errcode = '42501';
  end if;

  if char_length(v_question) < 1 then
    raise exception 'empty question' using errcode = '22023';
  end if;
  if char_length(v_question) > 255 then
    raise exception 'question too long' using errcode = '22023';
  end if;

  if p_options is null or array_length(p_options, 1) is null then
    raise exception 'options required' using errcode = '22023';
  end if;
  if array_length(p_options, 1) < 2 or array_length(p_options, 1) > 12 then
    raise exception 'options count' using errcode = '22023';
  end if;

  for v_i in 1 .. array_length(p_options, 1) loop
    v_raw := coalesce(p_options[v_i], '');
    v_clean := btrim(v_raw);
    if char_length(v_clean) < 1 then
      raise exception 'empty option' using errcode = '22023';
    end if;
    if char_length(v_clean) > 100 then
      raise exception 'option too long' using errcode = '22023';
    end if;
    if exists (
      select 1 from unnest(v_opts) as existing
       where lower(existing) = lower(v_clean)
    ) then
      raise exception 'duplicate option' using errcode = '22023';
    end if;
    v_opts := array_append(v_opts, v_clean);
  end loop;

  if p_closes_at is not null and p_closes_at <= now() then
    raise exception 'expiry must be in the future' using errcode = '22023';
  end if;

  if p_reply_to is not null and not exists (
    select 1 from public.messages m
     where m.id = p_reply_to
       and m.chat_id = p_chat
  ) then
    raise exception 'reply target is in another chat' using errcode = '22023';
  end if;

  -- الاستطلاعات مش رسايل كتير: ٢٠ في الساعة كفاية لأسوأ استخدام حقيقي.
  if not private.bump_rate('poll:' || v_me::text, 20, interval '1 hour') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  -- FIX: messages.client_msg_id نوعه uuid، والبارامتر text. بدون التحويل
  -- ده كل نداء create_poll بيرمي 42804. العميل بيولّد uuid v4 دايمًا.
  v_client_id := case
    when p_client_msg_id is null or btrim(p_client_msg_id) = '' then null
    else p_client_msg_id::uuid
  end;

  insert into public.messages (
    chat_id, sender_id, content, type, reply_to, client_msg_id, metadata
  )
  values (
    p_chat, v_me, v_question, 'poll', p_reply_to, v_client_id,
    jsonb_build_object('poll_id', v_poll::text)
  )
  returning * into v_msg;

  insert into public.polls (
    id, message_id, chat_id, question,
    allow_multiple, hide_voters, closes_at, created_by
  )
  values (
    v_poll, v_msg.id, p_chat, v_question,
    coalesce(p_allow_multiple, false), coalesce(p_hide_voters, false),
    p_closes_at, v_me
  );

  for v_i in 1 .. array_length(v_opts, 1) loop
    insert into public.poll_options (poll_id, position, text)
    values (v_poll, (v_i - 1)::smallint, v_opts[v_i]);
  end loop;

  return jsonb_build_object(
    'message', to_jsonb(v_msg),
    'poll', public._poll_json(v_poll, v_me)
  );
end;
$function$;
revoke all on function public.create_poll(p_chat uuid, p_question text, p_options text[], p_allow_multiple boolean, p_hide_voters boolean, p_closes_at timestamp with time zone, p_reply_to uuid, p_client_msg_id text) from public, anon, authenticated, service_role;
grant execute on function public.create_poll(p_chat uuid, p_question text, p_options text[], p_allow_multiple boolean, p_hide_voters boolean, p_closes_at timestamp with time zone, p_reply_to uuid, p_client_msg_id text) to authenticated;

-- ------------------------------------------------------------
-- delete_message_for_everyone
-- كان معرَّف في: patch_161_delete_window_media.sql
-- اللي زيادة في الحيّ: v_path text; / v_shared integer; (+16 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_message_for_everyone(p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me       uuid := (select auth.uid());
  v_msg      public.messages%rowtype;
  v_window   integer;
  v_is_admin boolean;
  v_is_group boolean;
  v_path     text;
  v_shared   integer;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required' using errcode = '28000';
  end if;
  if p_id is null then
    return false;
  end if;
  if not private.bump_rate('deleveryone:' || v_me::text, 30, interval '1 minute') then
    perform private.raise_rate_limited(60);
  end if;

  select * into v_msg from public.messages where id = p_id;
  if not found then
    return false;
  end if;

  if v_msg.deleted_at is not null then
    delete from public.message_reactions where message_id = p_id;
    return false;
  end if;

  select (c.type = 'group') into v_is_group
    from public.chats c where c.id = v_msg.chat_id;
  v_is_admin := coalesce(v_is_group, false) and public.chat_is_admin(v_msg.chat_id);

  if v_msg.sender_id <> v_me and not v_is_admin then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  if v_msg.sender_id = v_me then
    if v_msg.delete_everyone_until is null then
      select coalesce((payload #>> '{limits,delete_everyone_seconds}')::int, 172800)
        into v_window
        from public.app_remote_config
       where config_key = 'global';
      v_window := coalesce(v_window, 172800);
    end if;

    if now() >= coalesce(
         v_msg.delete_everyone_until,
         v_msg.created_at + make_interval(secs => v_window)
       ) then
      raise exception 'delete window closed' using errcode = '22023';
    end if;
  end if;

  v_path := coalesce(
    nullif(v_msg.metadata ->> 'path', ''),
    case when v_msg.content ~ '^(chat|status|avatar)/' then v_msg.content end
  );

  update public.messages
     set deleted_at = now()
   where id = p_id;

  delete from public.message_reactions where message_id = p_id;

  update public.messages
     set metadata = jsonb_set(metadata, '{reply_snapshot,preview}', '"رسالة محذوفة"'::jsonb, true)
   where metadata -> 'reply_snapshot' ->> 'id' = p_id::text
     and id <> p_id;

  if v_path is not null and v_path not like 'assets/%' then
    select count(*) into v_shared
      from public.messages m2
     where m2.deleted_at is null
       and m2.id <> p_id
       and (m2.metadata ->> 'path' = v_path or m2.metadata ->> 'thumb' = v_path);

    if v_shared = 0 then
      insert into public.media_deletion_queue (path, chat_id, reason)
      values (v_path, v_msg.chat_id, 'deleted_for_everyone')
      on conflict (path) do nothing;

      begin
        perform private.dispatch_media_deletions(50);
      exception when others then
        raise warning 'media delete dispatch failed: %', sqlerrm;
      end;
    end if;
  end if;

  return true;
end;
$function$;
revoke all on function public.delete_message_for_everyone(p_id uuid) from public, anon, authenticated, service_role;
grant execute on function public.delete_message_for_everyone(p_id uuid) to authenticated;

-- ------------------------------------------------------------
-- delete_my_messages
-- كان معرَّف في: patch_153_message_hides.sql
-- اللي زيادة في الحيّ: perform private.raise_rate_limited(60); / select distinct v_me, m.id (+5 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_my_messages(p_ids uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid := (select auth.uid());
  v_n  int;
begin
  if v_me is null then
    raise exception 'not signed in';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;
  if p_ids is null then
    return 0;
  end if;
  if array_length(p_ids, 1) is null
     or array_length(p_ids, 1) < 1
     or array_length(p_ids, 1) > 200 then
    raise exception 'between 1 and 200 ids at a time';
  end if;
  if not private.bump_rate('bulkdel:' || v_me::text, 30, interval '1 minute') then
    perform private.raise_rate_limited(60);
  end if;

  -- الإدراج في جملة منفصلة عن العدّ: جوه نفس الجملة الـCTE المعدّل
  -- ما بيتشافش في الاستعلام اللي بره.
  insert into public.message_hides (user_id, message_id)
  select distinct v_me, m.id
    from public.messages m
   where m.id = any(p_ids)
     and public.is_chat_member(m.chat_id)
  on conflict (user_id, message_id) do nothing;

  select count(*) into v_n
    from public.message_hides h
    join public.messages m on m.id = h.message_id
   where h.user_id = v_me
     and h.message_id = any(p_ids)
     and public.is_chat_member(m.chat_id);

  return v_n;
end;
$function$;
revoke all on function public.delete_my_messages(p_ids uuid[]) from public, anon, authenticated, service_role;
grant execute on function public.delete_my_messages(p_ids uuid[]) to authenticated;

-- ------------------------------------------------------------
-- edit_message
-- كان معرَّف في: patch_154_edit_and_delete_rpcs.sql
-- اللي زيادة في الحيّ: perform private.raise_rate_limited(60);
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.edit_message(p_id uuid, p_content text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me     uuid := (select auth.uid());
  v_msg    public.messages%rowtype;
  v_window integer;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required' using errcode = '28000';
  end if;
  if p_id is null then
    return false;
  end if;
  if not private.bump_rate('editmsg:' || v_me::text, 60, interval '1 minute') then
    perform private.raise_rate_limited(60);
  end if;

  select * into v_msg from public.messages where id = p_id;
  if not found then
    return false;
  end if;

  if v_msg.sender_id <> v_me then
    raise exception 'only the author can edit' using errcode = '42501';
  end if;
  if v_msg.deleted_at is not null then
    raise exception 'message already deleted' using errcode = '22023';
  end if;
  if v_msg.type <> 'text' then
    raise exception 'only text messages can be edited' using errcode = '22023';
  end if;
  if coalesce(btrim(p_content), '') = '' then
    raise exception 'empty content' using errcode = '22023';
  end if;

  select coalesce((payload #>> '{limits,edit_window_seconds}')::int, 900)
    into v_window
    from public.app_remote_config
   where config_key = 'global';
  v_window := coalesce(v_window, 900);

  if extract(epoch from (now() - v_msg.created_at)) >= v_window then
    raise exception 'edit window closed' using errcode = '22023';
  end if;

  if p_content = v_msg.content then
    return true;
  end if;

  update public.messages
     set content = p_content
   where id = p_id;

  return true;
end;
$function$;
revoke all on function public.edit_message(p_id uuid, p_content text) from public, anon, authenticated, service_role;
grant execute on function public.edit_message(p_id uuid, p_content text) to authenticated;

-- ------------------------------------------------------------
-- handle_new_user
-- كان معرَّف في: patch_016_signup_errors.sql
-- اللي زيادة في الحيّ: v_username text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')), ''); / v_display text := nullif(btrim(coalesce( (+10 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_username  text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')), '');
  v_display   text := nullif(btrim(coalesce(
                       new.raw_user_meta_data ->> 'display_name',
                       new.raw_user_meta_data ->> 'full_name',
                       new.raw_user_meta_data ->> 'name', '')), '');
  v_onboarded boolean := v_username is not null;
  v_placeholder text;
begin
  if v_username is null then
    v_placeholder := 'user_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
    v_display := coalesce(v_display, split_part(coalesce(new.email, ''), '@', 1), v_placeholder);
    insert into public.profiles (id, username, display_name, onboarded)
    values (new.id, v_placeholder, v_display, false);
    return new;
  end if;

  begin
    insert into public.profiles (id, username, display_name, onboarded)
    values (new.id, lower(v_username), coalesce(v_display, v_username), v_onboarded);
  exception
    when unique_violation then
      raise exception 'الاسم محجوز، اختار غيره' using errcode = 'P0001';
  end;

  return new;
end;
$function$;
revoke all on function public.handle_new_user() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- is_allowed
-- كان معرَّف في: patch_008_invites.sql
-- اللي زيادة في الحيّ: with who as (select coalesce(p_user, (select auth.uid())) as uid) / select exists (select 1 from public.allowed_users a, who where a.user_id = who.… (+6 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres , service_role=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_allowed(p_user uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with who as (select coalesce(p_user, (select auth.uid())) as uid)
  select exists (select 1 from public.allowed_users a, who where a.user_id = who.uid)
      or exists (select 1 from public.invite_redemptions r, who where r.user_id = who.uid)
      or exists (
           select 1 from public.allowed_emails e
            where lower(e.email) = lower(coalesce((select auth.jwt() ->> 'email'), ''))
         )
      or exists (
           select 1 from public.allowed_emails e
             join auth.users u on lower(u.email) = lower(e.email)
            where u.id = (select uid from who)
         );
$function$;
revoke all on function public.is_allowed(p_user uuid) from public, anon, authenticated, service_role;
grant execute on function public.is_allowed(p_user uuid) to authenticated, service_role;

-- ------------------------------------------------------------
-- is_chat_member
-- كان معرَّف في: patch_001_security.sql
-- اللي زيادة في الحيّ: select exists ( / where chat_id = p_chat and user_id = (select auth.uid())
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_chat_member(p_chat uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select exists (
    select 1 from public.chat_members
     where chat_id = p_chat and user_id = (select auth.uid())
  );
$function$;
revoke all on function public.is_chat_member(p_chat uuid) from public, anon, authenticated, service_role;
grant execute on function public.is_chat_member(p_chat uuid) to authenticated;

-- ------------------------------------------------------------
-- keepalive
-- كان معرَّف في: patch_001_security.sql
-- اللي زيادة في الحيّ: insert into public.activity_pings (source) values (left(coalesce(p_source, 'job'), 40));
-- ACL الحيّ: postgres=X/postgres , service_role=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.keepalive(p_source text DEFAULT 'job'::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  insert into public.activity_pings (source) values (left(coalesce(p_source, 'job'), 40));
end;
$function$;
revoke all on function public.keepalive(p_source text) from public, anon, authenticated, service_role;
grant execute on function public.keepalive(p_source text) to service_role;

-- ------------------------------------------------------------
-- mark_chat_read
-- كان معرَّف في: patch_155_mark_chat_read.sql
-- اللي زيادة في الحيّ: v_me uuid := (select auth.uid()); / v_seq bigint; (+4 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mark_chat_read(p_chat uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me   uuid := (select auth.uid());
  v_seq  bigint;
  v_new  bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;
  select seq into v_seq from public.chats where id = p_chat;
  if v_seq is null then raise exception 'chat not found'; end if;

  update public.chat_members
     set last_read_seq = greatest(coalesce(last_read_seq, 0), v_seq),
         unread_count  = 0,
         last_read_at  = now()
   where chat_id = p_chat and user_id = v_me
   returning last_read_seq into v_new;

  return coalesce(v_new, 0);
end;
$function$;
revoke all on function public.mark_chat_read(p_chat uuid) from public, anon, authenticated, service_role;
grant execute on function public.mark_chat_read(p_chat uuid) to authenticated;

-- ------------------------------------------------------------
-- my_starred_messages
-- كان معرَّف في: patch_013_clear_and_star.sql
-- اللي زيادة في الحيّ: join public.chat_members cm on cm.chat_id = m.chat_id and cm.user_id = s.user_id
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.my_starred_messages()
 RETURNS TABLE(message_id uuid, chat_id uuid, content text, type text, sender_id uuid, seq bigint, created_at timestamp with time zone, starred_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.message_id, m.chat_id, m.content, m.type, m.sender_id, m.seq, m.created_at, s.starred_at
    from public.message_stars s
    join public.messages m on m.id = s.message_id
    join public.chat_members cm on cm.chat_id = m.chat_id and cm.user_id = s.user_id
   where s.user_id = (select auth.uid())
     and m.deleted_at is null
   order by s.starred_at desc;
$function$;
revoke all on function public.my_starred_messages() from public, anon, authenticated, service_role;
grant execute on function public.my_starred_messages() to authenticated;

-- ------------------------------------------------------------
-- redeem_invite
-- كان معرَّف في: patch_008_invites.sql
-- اللي زيادة في الحيّ: v_raw text := upper(trim(coalesce(p_code, ''))); / v_hash text; (+14 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.redeem_invite(p_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me   uuid := (select auth.uid());
  v_raw  text := upper(trim(coalesce(p_code, '')));
  v_hash text;
  v_found text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if public.is_allowed(v_me) then return true; end if;
  if v_raw = '' then raise exception 'اكتب كود الدعوة'; end if;

  if not private.bump_rate('invite_try:' || v_me::text, 5, interval '15 minutes') then
    perform private.raise_rate_limited(900);
  end if;

  v_hash := encode(extensions.digest(v_raw, 'sha256'), 'hex');

  update public.invites
     set uses = uses + 1
   where code_hash = v_hash
     and not revoked
     and (expires_at is null or expires_at > now())
     and uses < max_uses
  returning code_hash into v_found;

  -- ملاحظة: بنرجّع false مش بنرمي استثناء. الاستثناء بيعمل rollback للمعاملة
  -- كلها، وده كان بيمسح عدّاد المحاولات نفسه، فحد المحاولات ما كانش بيشتغل.
  if v_found is null then
    return false;
  end if;

  insert into public.invite_redemptions (user_id, code_hash) values (v_me, v_hash)
  on conflict (user_id) do nothing;

  return true;
end;
$function$;
revoke all on function public.redeem_invite(p_code text) from public, anon, authenticated, service_role;
grant execute on function public.redeem_invite(p_code text) to authenticated;

-- ------------------------------------------------------------
-- revoke_invite
-- كان معرَّف في: patch_008_invites.sql
-- اللي زيادة في الحيّ: v_hash text; / v_hash := encode(extensions.digest(upper(trim(coalesce(p_code, ''))), 'sha256'), 'hex'); (+3 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.revoke_invite(p_code text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me uuid := (select auth.uid());
  v_hash text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  v_hash := encode(extensions.digest(upper(trim(coalesce(p_code, ''))), 'sha256'), 'hex');
  update public.invites set revoked = true
  where code_hash = v_hash and created_by = v_me;
  if not found then
    raise exception 'الكود مش موجود أو مش بتاعك';
  end if;
end; $function$;
revoke all on function public.revoke_invite(p_code text) from public, anon, authenticated, service_role;
grant execute on function public.revoke_invite(p_code text) to authenticated;

-- ------------------------------------------------------------
-- run_notification_outbox
-- كان معرَّف في: patch_181_outbox_cron.sql
-- اللي زيادة في الحيّ: perform public.dispatch_notification_outbox(50); / perform public.check_notification_outbox(); (+1 سطر)
-- ACL الحيّ: postgres=X/postgres , service_role=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.run_notification_outbox()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.dispatch_notification_outbox(50);
  perform public.check_notification_outbox();
end; $function$;
revoke all on function public.run_notification_outbox() from public, anon, authenticated, service_role;
grant execute on function public.run_notification_outbox() to service_role;

-- ------------------------------------------------------------
-- send_typing
-- كان معرَّف في: patch_040_send_typing.sql
-- اللي زيادة في الحيّ: v_me uuid := (select auth.uid()); / v_sent boolean := false; (+10 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres , service_role=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.send_typing(p_chat uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me   uuid := (select auth.uid());
  v_sent boolean := false;
begin
  if v_me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  if p_chat is null then raise exception 'missing chat' using errcode = '22023'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member' using errcode = '42501'; end if;
  if not public.chat_can_write(p_chat) then raise exception 'read only' using errcode = '42501'; end if;

  insert into public.typing_state (chat_id, user_id, updated_at)
  values (p_chat, v_me, now())
  on conflict (chat_id, user_id) do update
     set updated_at = now()
   where typing_state.updated_at < now() - interval '3 seconds'
  returning true into v_sent;

  return coalesce(v_sent, false);
end;
$function$;
revoke all on function public.send_typing(p_chat uuid) from public, anon, authenticated, service_role;
grant execute on function public.send_typing(p_chat uuid) to authenticated, service_role;

-- ------------------------------------------------------------
-- set_chat_wallpaper
-- كان معرَّف في: patch_024_wallpapers.sql
-- اللي زيادة في الحيّ: if not private.bump_rate('wallpaper:' || v_me::text, 30, interval '1 minute') then / perform private.raise_rate_limited(60); (+1 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_chat_wallpaper(p_chat uuid, p_wallpaper jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not private.bump_rate('wallpaper:' || v_me::text, 30, interval '1 minute') then
    perform private.raise_rate_limited(60);
  end if;

  if p_wallpaper is not null then
    if jsonb_typeof(p_wallpaper) <> 'object' then
      raise exception 'إعداد الخلفية مش صحيح';
    end if;
    if (p_wallpaper ->> 'kind') is null then
      raise exception 'إعداد الخلفية مش صحيح';
    end if;
    if pg_column_size(p_wallpaper) > 2048 then
      raise exception 'إعداد الخلفية كبير';
    end if;
  end if;

  update public.chat_members
     set wallpaper = p_wallpaper
   where chat_id = p_chat and user_id = v_me;

  if not found then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  return p_wallpaper;
end;
$function$;
revoke all on function public.set_chat_wallpaper(p_chat uuid, p_wallpaper jsonb) from public, anon, authenticated, service_role;
grant execute on function public.set_chat_wallpaper(p_chat uuid, p_wallpaper jsonb) to authenticated;

-- ------------------------------------------------------------
-- star_message
-- كان معرَّف في: patch_013_clear_and_star.sql
-- اللي زيادة في الحيّ: if not private.bump_rate('star:' || v_me::text, 60, interval '1 minute') then / perform private.raise_rate_limited(60);
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.star_message(p_message uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$

declare
  v_me   uuid := (select auth.uid());
  v_chat uuid;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not private.bump_rate('star:' || v_me::text, 60, interval '1 minute') then
    perform private.raise_rate_limited(60);
  end if;

  select chat_id into v_chat from public.messages where id = p_message;
  if v_chat is null then raise exception 'الرسالة مش موجودة'; end if;
  if not public.is_chat_member(v_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  insert into public.message_stars (user_id, message_id)
  values (v_me, p_message)
  on conflict (user_id, message_id) do nothing;
end;

$function$;
revoke all on function public.star_message(p_message uuid) from public, anon, authenticated, service_role;
grant execute on function public.star_message(p_message uuid) to authenticated;

-- ------------------------------------------------------------
-- tg_block_saved_chat_member
-- كان معرَّف في: — (مفيش ملف)
-- اللي زيادة في الحيّ: مفيش ملف في الريبو بيعرّف الدالة — الجسم هنا هو التعريف الوحيد
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_block_saved_chat_member()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if coalesce((select c.is_saved from public.chats c where c.id = new.chat_id), false)
     and exists (
       select 1 from public.chat_members m where m.chat_id = new.chat_id
     ) then
    raise exception 'الرسائل المحفوظة ما بتقبلش أعضاء';
  end if;
  return new;
end;
$function$;
revoke all on function public.tg_block_saved_chat_member() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_call_session
-- كان معرَّف في: patch_079_voice_calls.sql
-- اللي زيادة في الحيّ: مطابق للملف (مفيش سطر زيادة)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_call_session()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_payload jsonb;
  v_user    uuid;
begin
  v_payload := jsonb_build_object(
    'call_id',   new.id,
    'chat_id',   new.chat_id,
    'status',    new.status,
    'caller_id', new.caller_id,
    'callee_id', new.callee_id,
    'event',     tg_op
  );

  begin
    perform realtime.send(v_payload, 'call_changed', 'chat:' || new.chat_id::text, true);
  exception when others then null;
  end;

  -- وقناة كل طرف كمان (نمط patch_032): عشان أي جهاز مفتوح يستقبل المكالمة
  -- الواردة حتى لو مش فاتح شاشة المحادثة دي.
  foreach v_user in array array[new.caller_id, new.callee_id]
  loop
    begin
      perform realtime.send(v_payload, 'call_changed', 'user:' || v_user::text, true);
    exception when others then null;
    end;
  end loop;

  return null;
end;
$function$;
revoke all on function public.tg_broadcast_call_session() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_call_signal
-- كان معرَّف في: patch_096_call_signal_payload_broadcast.sql
-- اللي زيادة في الحيّ: 'from_user', new.from_user, 'payload', new.payload
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_call_signal()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_chat uuid;
begin
  select c.chat_id into v_chat from public.call_sessions c where c.id = new.call_id;
  if v_chat is null then
    return null;
  end if;
  begin
    perform realtime.send(
      jsonb_build_object(
        'call_id',   new.call_id,
        'signal_id', new.id,
        'kind',      new.kind,
        'from_user', new.from_user, 'payload', new.payload
      ),
      'call_signal',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$function$;
revoke all on function public.tg_broadcast_call_signal() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_chat_member
-- كان معرَّف في: patch_171_chat_changed_broadcast.sql
-- اللي زيادة في الحيّ: مطابق للملف (مفيش سطر زيادة)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_chat_member()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  begin
    perform realtime.send(
      jsonb_build_object('chat_id', new.chat_id, 'event', 'chat_changed'),
      'chat_changed',
      'user:' || new.user_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$function$;
revoke all on function public.tg_broadcast_chat_member() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_message
-- كان معرَّف في: patch_039_message_payload_broadcast.sql
-- اللي زيادة في الحيّ: 'chat_id', new.chat_id, / 'seq', new.seq, (+3 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_message()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_member uuid;
  v_full   jsonb;
begin
  v_full := jsonb_build_object(
    'chat_id', new.chat_id,
    'seq',     new.seq,
    'event',   tg_op,
    'msg',     to_jsonb(new)
  );

  if octet_length(v_full::text) > 6000 then
    v_full := jsonb_build_object(
      'chat_id',   new.chat_id,
      'seq',       new.seq,
      'event',     tg_op,
      'sender_id', new.sender_id,
      'truncated', true
    );
  end if;

  begin
    perform realtime.send(
      v_full,
      'message_changed',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;

  for v_member in
    select cm.user_id from public.chat_members cm where cm.chat_id = new.chat_id
  loop
    begin
      perform realtime.send(
        jsonb_build_object('chat_id', new.chat_id, 'seq', new.seq, 'event', tg_op, 'sender_id', new.sender_id),
        'message_changed',
        'user:' || v_member::text,
        true
      );
    exception when others then null;
    end;
  end loop;

  return null;
end;
$function$;
revoke all on function public.tg_broadcast_message() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_pin
-- كان معرَّف في: patch_033_pinned_messages.sql
-- اللي زيادة في الحيّ: v_msg uuid := coalesce(new.message_id, old.message_id); / jsonb_build_object('chat_id', v_chat, 'message_id', v_msg, 'event', tg_op), (+1 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_pin()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_chat uuid := coalesce(new.chat_id, old.chat_id);
  v_msg uuid := coalesce(new.message_id, old.message_id);
begin
  begin
    perform realtime.send(
      jsonb_build_object('chat_id', v_chat, 'message_id', v_msg, 'event', tg_op),
      'message_pinned', 'chat:' || v_chat::text, true
    );
  exception when others then null;
  end;
  return null;
end;
$function$;
revoke all on function public.tg_broadcast_pin() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_poll_vote
-- كان معرَّف في: patch_172_polls.sql
-- اللي زيادة في الحيّ: v_chat uuid; / v_msg uuid; (+12 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_poll_vote()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_chat  uuid;
  v_msg   uuid;
  v_polls uuid[];
  r       record;
begin
  -- statement-level: حدث واحد لكل استطلاع اتلمس في البيان، مش لكل صوت.
  -- (Postgres بيرفض transition table على تريجر بأكتر من حدث، ففيه تريجرين
  --  منفصلين — واحد للإدخال وواحد للحذف — وبيختار الجدول حسب tg_op.)
  if tg_op = 'INSERT' then
    select array_agg(distinct poll_id) into v_polls
      from new_rows where poll_id is not null;
  else
    select array_agg(distinct poll_id) into v_polls
      from old_rows where poll_id is not null;
  end if;

  if v_polls is null then
    return null;
  end if;

  for r in select unnest(v_polls) as poll_id loop
    select p.chat_id, p.message_id
      into v_chat, v_msg
      from public.polls p
     where p.id = r.poll_id;

    continue when v_chat is null;

    begin
      perform realtime.send(
        jsonb_build_object(
          'chat_id', v_chat,
          'poll_id', r.poll_id,
          'message_id', v_msg,
          'event', tg_op
        ),
        'poll_changed',
        'chat:' || v_chat::text,
        true
      );
    exception when others then null;
    end;
  end loop;
  return null;
end;
$function$;
revoke all on function public.tg_broadcast_poll_vote() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_reaction
-- كان معرَّف في: patch_034_reaction_broadcast.sql
-- اللي زيادة في الحيّ: declare v_message uuid := coalesce(new.message_id, old.message_id); v_chat uuid; / if v_chat is null then return null; end if; (+3 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_reaction()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_message uuid := coalesce(new.message_id, old.message_id); v_chat uuid;
begin
  select m.chat_id into v_chat from public.messages m where m.id = v_message;
  if v_chat is null then return null; end if;
  begin
    perform realtime.send(jsonb_build_object('chat_id', v_chat, 'message_id', v_message, 'event', tg_op),
                          'reaction_changed', 'chat:' || v_chat::text, true);
  exception when others then null;
  end;
  return null;
end; $function$;
revoke all on function public.tg_broadcast_reaction() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_broadcast_typing
-- كان معرَّف في: — (مفيش ملف)
-- اللي زيادة في الحيّ: مفيش ملف في الريبو بيعرّف الدالة — الجسم هنا هو التعريف الوحيد
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_broadcast_typing()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id',    new.chat_id,
        'user_id',    new.user_id,
        'updated_at', new.updated_at,
        'event',      tg_op
      ),
      'typing',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$function$;
revoke all on function public.tg_broadcast_typing() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_message_rate_limit
-- كان معرَّف في: patch_122_message_rate_limit_live_sync.sql
-- اللي زيادة في الحيّ: raise sqlstate 'PGRST' using / message = json_build_object( (+19 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_message_rate_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_recent    int;
  v_oldest    timestamptz;
  v_in_chat   int;
  v_chat_old  timestamptz;
  v_wait      int;
begin
  select count(*), min(created_at)
    into v_recent, v_oldest
    from public.messages
   where sender_id = new.sender_id
     and created_at > now() - interval '10 seconds';

  if v_recent >= 30 then
    v_wait := greatest(1, ceil(extract(epoch from (v_oldest + interval '10 seconds' - now())))::int);
    raise sqlstate 'PGRST' using
      message = json_build_object(
        'code', '429',
        'message', format('slow down: %s رسالة في 10 ثواني (الحد 30). جرّب تاني بعد %s ثانية', v_recent, v_wait),
        'hint', 'retry_after_seconds=' || v_wait
      )::text,
      detail = json_build_object(
        'status', 429,
        'headers', json_build_object('Retry-After', v_wait::text)
      )::text;
  end if;

  select count(*), min(created_at)
    into v_in_chat, v_chat_old
    from public.messages
   where sender_id = new.sender_id
     and chat_id = new.chat_id
     and created_at > now() - interval '10 seconds';

  if v_in_chat >= 20 then
    v_wait := greatest(1, ceil(extract(epoch from (v_chat_old + interval '10 seconds' - now())))::int);
    raise sqlstate 'PGRST' using
      message = json_build_object(
        'code', '429',
        'message', format('slow down: %s رسالة في المحادثة دي في 10 ثواني (الحد 20). جرّب تاني بعد %s ثانية', v_in_chat, v_wait),
        'hint', 'retry_after_seconds=' || v_wait
      )::text,
      detail = json_build_object(
        'status', 429,
        'headers', json_build_object('Retry-After', v_wait::text)
      )::text;
  end if;

  return new;
end;
$function$;
revoke all on function public.tg_message_rate_limit() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_message_seq
-- كان معرَّف في: patch_161_delete_window_media.sql
-- اللي زيادة في الحيّ: last_sender_id = new.sender_id, / last_message_type = new.type
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_message_seq()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_window integer;
begin
  select coalesce((payload #>> '{limits,delete_everyone_seconds}')::int, 172800)
    into v_window
    from public.app_remote_config
   where config_key = 'global';
  v_window := coalesce(v_window, 172800);

  update public.chats
     set seq               = chats.seq + 1,
         last_message_text = left(new.content, 140),
         last_message_at   = new.created_at,
         last_sender_id    = new.sender_id,
         last_message_type = new.type
   where id = new.chat_id
  returning seq into new.seq;

  if new.seq is null then
    raise exception 'chat % not found', new.chat_id;
  end if;

  new.delete_everyone_until :=
      coalesce(new.created_at, now()) + make_interval(secs => v_window);

  return new;
end;
$function$;
revoke all on function public.tg_message_seq() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- tg_read_receipt
-- كان معرَّف في: patch_062_read_receipts.sql
-- اللي زيادة في الحيّ: jsonb_build_object('user_id', new.user_id, 'chat_id', new.chat_id, 'last_read_seq', new.last_read_seq), / 'read_receipt', 'chat:' || new.chat_id::t… (+3 سطر)
-- ACL الحيّ: postgres=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_read_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_member uuid;
begin
  if new.last_read_seq is distinct from old.last_read_seq then
    begin
      perform realtime.send(
        jsonb_build_object('user_id', new.user_id, 'chat_id', new.chat_id, 'last_read_seq', new.last_read_seq),
        'read_receipt', 'chat:' || new.chat_id::text, true
      );
    exception when others then null;
    end;

    for v_member in select user_id from public.chat_members cm where cm.chat_id = new.chat_id loop
      begin
        perform realtime.send(
          jsonb_build_object('user_id', new.user_id, 'chat_id', new.chat_id, 'last_read_seq', new.last_read_seq),
          'read_receipt', 'user:' || v_member::text, true
        );
      exception when others then null;
      end;
    end loop;
  end if;
  return null;
end;
$function$;
revoke all on function public.tg_read_receipt() from public, anon, authenticated, service_role;

-- ------------------------------------------------------------
-- toggle_reaction
-- كان معرَّف في: patch_127_reaction_rate_limit_sync.sql
-- اللي زيادة في الحيّ: perform private.raise_rate_limited(60);
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.toggle_reaction(p_message uuid, p_emoji text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me       uuid := (select auth.uid());
  v_chat     uuid;
  v_emoji    text := nullif(btrim(coalesce(p_emoji, '')), '');
  v_existing text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if not private.bump_rate('react:' || v_me::text, 120, interval '1 minute') then
    perform private.raise_rate_limited(60);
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
$function$;
revoke all on function public.toggle_reaction(p_message uuid, p_emoji text) from public, anon, authenticated, service_role;
grant execute on function public.toggle_reaction(p_message uuid, p_emoji text) to authenticated;

-- ------------------------------------------------------------
-- username_available
-- كان معرَّف في: patch_016_signup_errors.sql
-- اللي زيادة في الحيّ: v_me uuid := (select auth.uid()); / v_key text := 'uname:' || coalesce(v_me::text, 'anon'); (+4 سطر)
-- ACL الحيّ: postgres=X/postgres , authenticated=X/postgres , anon=X/postgres
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.username_available(p_username text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me  uuid := (select auth.uid());
  v_key text := 'uname:' || coalesce(v_me::text, 'anon');
begin
  if not private.bump_rate(v_key, 60, interval '1 minute') then
    perform private.raise_rate_limited(60);
  end if;
  return coalesce(btrim(p_username), '') <> ''
     and not exists (select 1 from public.profiles where username = lower(btrim(p_username)));
end;
$function$;
revoke all on function public.username_available(p_username text) from public, anon, authenticated, service_role;
grant execute on function public.username_available(p_username text) to authenticated, anon;

commit;

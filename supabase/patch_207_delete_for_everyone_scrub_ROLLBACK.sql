-- patch_207_delete_for_everyone_scrub_ROLLBACK.sql
--
-- بيرجّع دالة `delete_message_for_everyone` لنسختها الحيّة قبل patch_207
-- (اللي في patch_203_live_functions_sync.sql).
--
-- **ملحوظة مهمة:** المحتوى اللي patch_207 مسحه من الصفوف المحذوفة **مش
-- بيرجع** — ده كان الغرض. الرجوع بيعيد السلوك بس (تعليم deleted_at من غير
-- مسح المحتوى) للرسايل الجديدة.
begin;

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

commit;

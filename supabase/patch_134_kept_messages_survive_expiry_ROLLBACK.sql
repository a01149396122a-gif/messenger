-- patch_134_kept_messages_survive_expiry_ROLLBACK.sql
--
-- بيرجّع `private.purge_expired_messages` لنسختها في patch_086:
-- من غير استثناء الرسائل المحفوظة (أي رسالة عدّى وقتها بتتمسح، محفوظة أو لأ).
--
-- تحذير: الرجوع ده بيرجّع المشكلة الأصلية — «احتفظ بالرسالة» بيبقى وعد
-- السيرفر بيخلفه بعد دقيقة.

create or replace function private.purge_expired_messages(p_limit integer default 500)
returns integer
language plpgsql
security definer
set search_path = 'private', 'public', 'pg_temp'
as $$
declare
  v_rows  jsonb;
  v_paths text[];
  v_count integer := 0;
  r       record;
begin
  with due as (
    select m.id, m.chat_id, m.expires_at
      from public.messages m
     where m.expires_at is not null
       and m.expires_at <= now()
     order by m.expires_at
     limit greatest(coalesce(p_limit, 500), 1)
     for update skip locked
  ), picked as (
    select d.id, d.chat_id,
           coalesce(
             nullif(m.metadata ->> 'path', ''),
             case when m.content ~ '^(chat|status|avatar)/' then m.content end
           ) as path
      from due d
      join public.messages m on m.id = d.id
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'chat_id', chat_id, 'path', path)), '[]'::jsonb),
         array_agg(distinct path) filter (where path is not null)
    into v_rows, v_paths
    from picked;

  if jsonb_array_length(v_rows) = 0 then
    return 0;
  end if;

  if v_paths is not null and array_length(v_paths, 1) > 0 then
    insert into public.media_deletion_queue (path, chat_id, reason)
    select p.path, (array_agg(p.chat_id))[1], 'disappearing'
      from (
        select (e ->> 'chat_id')::uuid as chat_id, e ->> 'path' as path
          from jsonb_array_elements(v_rows) as e
         where e ->> 'path' is not null
      ) p
     group by p.path
    on conflict (path) do nothing;
  end if;

  delete from public.messages
   where id in (select (e ->> 'id')::uuid from jsonb_array_elements(v_rows) as e);
  get diagnostics v_count = row_count;

  for r in
    select (e ->> 'chat_id')::uuid as chat_id,
           jsonb_agg((e ->> 'id')::uuid) as ids
      from jsonb_array_elements(v_rows) as e
     group by 1
  loop
    update public.chats c
       set last_message_text = coalesce((
             select left(m.content, 140)
               from public.messages m
              where m.chat_id = c.id
                and m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
              order by m.seq desc
              limit 1), ''),
           last_message_at = coalesce((
             select m.created_at
               from public.messages m
              where m.chat_id = c.id
                and m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
              order by m.seq desc
              limit 1), c.last_message_at)
     where c.id = r.chat_id;

    perform realtime.send(
      jsonb_build_object('event', 'messages_expired', 'chat_id', r.chat_id, 'ids', r.ids),
      'messages_expired',
      'chat:' || r.chat_id::text,
      true
    );
  end loop;

  perform private.dispatch_media_deletions(200);

  return v_count;
end;
$$;

revoke all on function private.purge_expired_messages(integer) from public, anon, authenticated;
grant execute on function private.purge_expired_messages(integer) to service_role;

-- patch_021_soft_delete_and_preview.sql
-- Item 3 of the audit.
-- Already true before this patch: a soft delete wipes content to an em dash, and
-- tg_guard_message_update already recomputes chats.last_message_text on edit and on delete.
-- What was missing:
--   1) metadata survived a soft delete, so a deleted message could still carry its payload,
--   2) chat_list exposed chats.last_message_text to a member who had cleared the chat.

begin;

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
    new.metadata := '{}'::jsonb;   -- was missing: deleted messages kept their payload (column is NOT NULL)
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

create or replace view public.chat_list
with (security_invoker = true) as
SELECT c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
       CASE WHEN c.seq <= COALESCE(m.cleared_seq, 0::bigint) THEN ''::text
            ELSE c.last_message_text END AS last_message_text,
       c.last_message_at, c.last_sender_id, m.role AS my_role,
       ( SELECT COALESCE(json_agg(json_build_object('user_id', cm.user_id, 'role', cm.role, 'username', p.username, 'display_name', p.display_name, 'avatar_url', p.avatar_url, 'last_read_seq', CASE WHEN c.type = 'direct'::text THEN cm.last_read_seq ELSE NULL::bigint END)), '[]'::json) AS "coalesce" FROM chat_members cm LEFT JOIN profiles p ON p.id = cm.user_id WHERE cm.chat_id = c.id) AS members,
       m.last_read_seq AS my_last_read_seq,
       GREATEST(c.seq - COALESCE(m.last_read_seq, 0::bigint), 0::bigint) AS unread_count,
       ( SELECT min(cm2.last_read_seq) AS min FROM chat_members cm2 WHERE cm2.chat_id = c.id AND cm2.user_id <> (( SELECT auth.uid() AS uid))) AS group_min_read_seq
  FROM chats c
  JOIN chat_members m ON m.chat_id = c.id AND m.user_id = (( SELECT auth.uid() AS uid));

commit;

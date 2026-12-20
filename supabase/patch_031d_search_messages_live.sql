-- patch_031d_search_messages_live.sql
-- The live definition of public.search_messages as it stands on 2026-12-20 16:34 EET,
-- read back from pg_get_functiondef and reformatted in whitespace only.
-- patch_029_search.sql created it; patch_031c made it VOLATILE and added the
-- "حساب محذوف" sender name. This file is the whole function in one piece for the repo.
--
-- Supersedes the builder's patch_025_search_all.sql, which is a plain ILIKE search with no
-- Arabic normalisation, no indexes and no rate limit.

CREATE OR REPLACE FUNCTION public.search_messages(p_query text, p_limit integer DEFAULT 30)
RETURNS TABLE(
  message_id uuid,
  chat_id uuid,
  chat_title text,
  sender_id uuid,
  sender_name text,
  snippet text,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_me uuid := (select auth.uid());
  v_norm text := public.ar_norm(btrim(coalesce(p_query, '')));
  v_limit int := least(greatest(coalesce(p_limit, 30), 1), 50);
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
  if char_length(v_norm) < 2 then return; end if;

  if not private.bump_rate('search:' || v_me::text, 60, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  return query
  select m.id,
         m.chat_id,
         coalesce(nullif(c.title, ''), '') as chat_title,
         m.sender_id,
         case when m.sender_id is null then 'حساب محذوف'
              else coalesce(p.display_name, p.username, '') end as sender_name,
         left(m.content, 140) as snippet,
         m.created_at
    from public.messages m
    join public.chat_members cm on cm.chat_id = m.chat_id and cm.user_id = v_me
    join public.chats c on c.id = m.chat_id
    left join public.profiles p on p.id = m.sender_id
   where m.deleted_at is null
     and m.seq > coalesce(cm.cleared_seq, 0)
     and ( to_tsvector('simple', public.ar_norm(m.content)) @@ plainto_tsquery('simple', v_norm)
        or public.ar_norm(m.content) like '%' || v_norm || '%' )
   order by m.created_at desc
   limit v_limit;
end;
$function$;

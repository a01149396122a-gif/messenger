-- patch_112_search_chat_title.sql
-- عنوان المحادثة في نتايج البحث.
--
-- المشكلة: `search_messages` كانت بترجّع `coalesce(nullif(c.title, ''), '')`
-- كعنوان، و`chats.title` فاضي في المحادثة الفردية (الاسم بيتحسب من الطرف
-- التاني في `chat_list`)، فكل نتايج البحث في الفردية كانت بتظهر بعنوان
-- «محادثة».
--
-- الحل: نفس الدالة (patch_108) من غير أي تغيير في التوقيع أو شكل النتيجة،
-- بس تعبير `chat_title` بقى بيسقط لاسم الطرف التاني في الفردية. الفرعين
-- (كلمة واحدة / أكتر من كلمة) اتغيّروا الاتنين.
--
-- مطبَّق على الإنتاج: 2026-12-21 23:20 (Africa/Cairo).
--   قبل: 90.80 / 89.63 / 92.05 / 88.78 / 29.96 مللي (وسيط 90.80)، 30 نتيجة،
--        وعنوان فاضي في كل نتايج الفردية.
--   بعد: 90.08 / 90.95 / 90.11 / 31.90 / 29.57 مللي (وسيط 90.11)، 30 نتيجة،
--        30 منهم بعنوان.
--   الفرق في الوسيط: −0.8% (النمط المزدوج 90/30 موجود قبل وبعد، مش من
--   التغيير).
--
-- العميل كمان بيتعامل مع الغياب: `_fillSearchChatTitles` في
-- supabase_chat_repository.dart بتملا العنوان من `chat_list` لو رجع فاضي،
-- فالترتيب بين النسختين مش حساس.

create or replace function public.search_messages(
  p_query text,
  p_limit integer default 30,
  p_type text default null::text,
  p_sender uuid default null::uuid,
  p_from timestamp with time zone default null::timestamp with time zone,
  p_to timestamp with time zone default null::timestamp with time zone
)
returns table(
  message_id uuid,
  chat_id uuid,
  chat_title text,
  sender_id uuid,
  sender_name text,
  snippet text,
  created_at timestamp with time zone
)
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_me uuid := (select auth.uid());
  v_norm text := public.ar_norm_digits(btrim(coalesce(p_query, '')));
  v_limit int := least(greatest(coalesce(p_limit, 30), 1), 50);
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
  if char_length(v_norm) < 2 then return; end if;

  if not private.bump_rate('search:' || v_me::text, 60, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  -- كلمة واحدة (الحالة الغالبة): LIKE واحد على النص المطبَّع = فهرس trigram.
  if position(' ' in v_norm) = 0 then
    return query
    select m.id,
           m.chat_id,
           -- الفردية عنوانها فاضي في الجدول (الاسم بيتحسب من الطرف التاني)،
         -- فالبحث كان بيرجّع كل نتايج الفردية بعنوان «محادثة».
         coalesce(
           nullif(c.title, ''),
           case when c.type = 'direct' then (
             select coalesce(nullif(btrim(p2.display_name), ''), p2.username, '')
               from public.chat_members cm2
               join public.profiles p2 on p2.id = cm2.user_id
              where cm2.chat_id = c.id and cm2.user_id <> v_me
              limit 1
           ) else '' end,
           ''
         ) as chat_title,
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
       and (p_type is null or m.type = p_type)
       and (p_sender is null or m.sender_id = p_sender)
       and (p_from is null or m.created_at >= p_from)
       and (p_to is null or m.created_at <= p_to)
       and public.ar_norm_digits(m.content) like '%' || v_norm || '%'
     order by m.created_at desc
     limit v_limit;
    return;
  end if;

  -- أكتر من كلمة: كل الكلمات موجودة بأي ترتيب.
  return query
  select m.id,
         m.chat_id,
         -- الفردية عنوانها فاضي في الجدول (الاسم بيتحسب من الطرف التاني)،
         -- فالبحث كان بيرجّع كل نتايج الفردية بعنوان «محادثة».
         coalesce(
           nullif(c.title, ''),
           case when c.type = 'direct' then (
             select coalesce(nullif(btrim(p2.display_name), ''), p2.username, '')
               from public.chat_members cm2
               join public.profiles p2 on p2.id = cm2.user_id
              where cm2.chat_id = c.id and cm2.user_id <> v_me
              limit 1
           ) else '' end,
           ''
         ) as chat_title,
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
     and (p_type is null or m.type = p_type)
     and (p_sender is null or m.sender_id = p_sender)
     and (p_from is null or m.created_at >= p_from)
     and (p_to is null or m.created_at <= p_to)
     and to_tsvector('simple', public.ar_norm_digits(m.content))
         @@ plainto_tsquery('simple', v_norm)
   order by m.created_at desc
   limit v_limit;
end;
$function$;

revoke all on function public.search_messages(text, integer, text, uuid, timestamptz, timestamptz)
  from public, anon;
grant execute on function public.search_messages(text, integer, text, uuid, timestamptz, timestamptz)
  to authenticated;

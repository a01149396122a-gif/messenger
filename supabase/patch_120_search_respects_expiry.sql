-- patch_120_search_respects_expiry.sql
--
-- ١) الرسالة اللي اختفت (expires_at <= now()) مالهاش وجود عند أي عميل — RLS
--    بتخفيها — لكن search_messages وsearch_messages_in_chat (SECURITY DEFINER،
--    بتقرا الجدول من غير RLS) ما كانوش بيفلتروا عليها. يعني نص رسالة «اختفت»
--    كان لسه بيطلع في البحث لحد ما جوب التنضيف يمسح الصف (دقيقة، وأكتر لو
--    الطابور اتأخر عن 500 رسالة/دقيقة). الإصلاح: نفس شرط RLS جوه الدالتين.
--
-- ٢) message_mentions(p_chat, p_text) كانت بترجّع أسماء/معرّفات الأعضاء
--    المذكورين في أي محادثة من غير ما تتأكد إن المستدعي عضو فيها. أي حساب
--    مفعّل كان يقدر يجرّب @usernames على chat_id ويعرف مين في المحادثة.
--    الإصلاح: شرط is_chat_member(p_chat) — نفس شرط chat_presence.
--
-- آمن يتشغّل أكتر من مرة (create or replace). التوقيعات والصلاحيات زي ما هي.

begin;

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
       and (m.expires_at is null or m.expires_at > now())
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
     and (m.expires_at is null or m.expires_at > now())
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

create or replace function public.search_messages_in_chat(
  p_query text,
  p_chat uuid,
  p_limit integer default 50
)
returns setof public.messages
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_me uuid := (select auth.uid());
  v_norm text := public.ar_norm_digits(btrim(coalesce(p_query, '')));
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 100);
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
  if p_chat is null then raise exception 'chat_required'; end if;
  if char_length(v_norm) < 2 then return; end if;

  -- العضوية: نفس شرط القراءة، مش أكتر.
  if not exists (
    select 1 from public.chat_members cm
     where cm.chat_id = p_chat and cm.user_id = v_me
  ) then
    raise exception 'not_a_member';
  end if;

  -- نفس ميزانية البحث العامة (60 في الدقيقة) عشان الدالتين ما يبقوش باب
  -- خلفي لتجاوز الحد.
  if not private.bump_rate('search:' || v_me::text, 60, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  -- كلمة واحدة (الحالة الغالبة): LIKE واحد على النص المطبَّع، وده اللي فهرس
  -- trigram بيخدمه (مقاس: 0.017ms بدل 130ms — الأرقام تحت).
  if position(' ' in v_norm) = 0 then
    return query
    select m.*
      from public.messages m
      join public.chat_members cm
        on cm.chat_id = m.chat_id and cm.user_id = v_me
     where m.chat_id = p_chat
       and m.deleted_at is null
       and (m.expires_at is null or m.expires_at > now())
       and m.seq > coalesce(cm.cleared_seq, 0)
       and public.ar_norm_digits(m.content) like '%' || v_norm || '%'
     order by m.seq desc
     limit v_limit;
    return;
  end if;

  -- أكتر من كلمة: tsquery بيطلب كل الكلمات (بأي ترتيب) زي plainto_tsquery.
  -- الفروع منفصلة عن قصد: لو حطينا الـCASE جوه استعلام واحد، المخطِّط مش
  -- بيقدر يستخدم الفهرس في أي فرع.
  return query
  select m.*
    from public.messages m
    join public.chat_members cm
      on cm.chat_id = m.chat_id and cm.user_id = v_me
   where m.chat_id = p_chat
     and m.deleted_at is null
     and (m.expires_at is null or m.expires_at > now())
     and m.seq > coalesce(cm.cleared_seq, 0)
     and to_tsvector('simple', public.ar_norm_digits(m.content))
         @@ plainto_tsquery('simple', v_norm)
   order by m.seq desc
   limit v_limit;
end;
$function$;

revoke all on function public.search_messages_in_chat(text, uuid, integer)
  from public, anon;
grant execute on function public.search_messages_in_chat(text, uuid, integer)
  to authenticated;

-- المنشن: نفس الدالة من patch_111 + شرط العضوية.
create or replace function public.message_mentions(p_chat uuid, p_text text)
returns uuid[]
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(array_agg(distinct cm.user_id), '{}'::uuid[])
    from regexp_matches(coalesce(p_text, ''), '(?<![\w@])@([A-Za-z0-9_]{2,32})', 'g') as m(token)
    join public.profiles p
      on lower(p.username) = lower(m.token[1])
    join public.chat_members cm
      on cm.chat_id = p_chat
     and cm.user_id = p.id
   where public.is_chat_member(p_chat);
$$;

revoke execute on function public.message_mentions(uuid, text) from public, anon;
grant  execute on function public.message_mentions(uuid, text) to authenticated;

commit;

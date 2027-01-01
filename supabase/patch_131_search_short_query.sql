-- patch_131_search_short_query.sql
-- «ال» بترجّع صفر نتايج والبحث بيقول «مفيش» وهي في كل رسالة تقريبًا.
--
-- السبب: الدالتين بيطبّعوا الاستعلام بـ`ar_norm` **قبل** فحص الطول:
--
--     v_norm := public.ar_norm_digits(btrim(p_query));
--     if char_length(v_norm) < 2 then return; end if;
--
-- و`ar_norm` بيشيل «ال» التعريف من أول الكلمة. استعلام هو «ال» لوحده
-- بيتطبّع لسلسلة فاضية، فالدالة بترجع **صفر صفوف في سكوت** — من غير خطأ
-- ومن غير أي إشارة، والشاشة بتقول «مفيش نتايج». «ا» (حرف واحد) ما بيوصلش
-- للسيرفر أصلًا (العميل بيقفل تحت حرفين) فبيرجّع نتايج من المطابقة
-- المحلية — وده اللي خلّى الفرق يبان.
--
-- الإصلاح: فرع إضافي للاستعلام اللي التطبيع بيقصّره — مطابقة خام
-- (`content ilike`) على النص زي ما المستخدم كتبه، بدل `return` فاضي.
-- الفرع ده:
--   • ما بيشتغلش خالص لو `ar_norm` عندك مش بيشيل «ال» (الطول هيفضل ≥ 2)،
--     فتطبيقه آمن على أي نسخة من الدالة.
--   • من غير فهرس (seq scan) — مقصود: الاستعلام قصير ونادر، والبديل
--     `OR` مع الفرع المفهرس كان هيمنع استخدام الفهرس في كل الاستعلامات
--     (نفس السبب اللي في patch_105).
--
-- الفهرسة: الفهرس الحالي `messages_ar_norm_digits_trgm_idx` مش بيخدم
-- `ilike` على `content` الخام. لو الفرع ده بقى ساخن، الفهر المناسب:
--   create index concurrently if not exists messages_content_trgm_idx
--     on public.messages using gin (content gin_trgm_ops);
-- (اتسابه تعليق مش تنفيذ: الحجم مش مقيس.)
--
-- التحقق بعد التطبيق:
--   select public.ar_norm_digits('ال');            -- لو رجّع '' يبقى ده العيب
--   select count(*) from public.search_messages('ال');
--   select count(*) from public.search_messages_in_chat('ال', '<chat-uuid>');

begin;

-- ١) البحث العام (patch_108 + patch_112) + فرع الاستعلام القصير.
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
  v_raw text := btrim(coalesce(p_query, ''));
  v_norm text := public.ar_norm_digits(v_raw);
  v_limit int := least(greatest(coalesce(p_limit, 30), 1), 50);
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  -- الاستعلام اللي التطبيع بيقصّره (زي «ال»): مطابقة خام بدل صفر نتايج.
  if char_length(v_norm) < 2 then
    if char_length(v_raw) < 2 then return; end if;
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
       and (p_type is null or m.type = p_type)
       and (p_sender is null or m.sender_id = p_sender)
       and (p_from is null or m.created_at >= p_from)
       and (p_to is null or m.created_at <= p_to)
       and m.content ilike '%' || v_raw || '%'
     order by m.created_at desc
     limit v_limit;
    return;
  end if;

  if not private.bump_rate('search:' || v_me::text, 60, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  -- كلمة واحدة (الحالة الغالبة): LIKE واحد على النص المطبَّع = فهرس trigram.
  if position(' ' in v_norm) = 0 then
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

-- ٢) البحث جوه المحادثة (patch_105) + نفس الفرع.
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
  v_raw text := btrim(coalesce(p_query, ''));
  v_norm text := public.ar_norm_digits(v_raw);
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 100);
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
  if p_chat is null then raise exception 'chat_required'; end if;

  -- العضوية: نفس شرط القراءة، مش أكتر.
  if not exists (
    select 1 from public.chat_members cm
     where cm.chat_id = p_chat and cm.user_id = v_me
  ) then
    raise exception 'not_a_member';
  end if;

  -- الاستعلام اللي التطبيع بيقصّره (زي «ال»): مطابقة خام بدل صفر نتايج.
  if char_length(v_norm) < 2 then
    if char_length(v_raw) < 2 then return; end if;
    return query
    select m.*
      from public.messages m
      join public.chat_members cm
        on cm.chat_id = m.chat_id and cm.user_id = v_me
     where m.chat_id = p_chat
       and m.deleted_at is null
       and m.seq > coalesce(cm.cleared_seq, 0)
       and m.content ilike '%' || v_raw || '%'
     order by m.seq desc
     limit v_limit;
    return;
  end if;

  -- نفس ميزانية البحث العامة (60 في الدقيقة) عشان الدالتين ما يبقوش باب
  -- خلفي لتجاوز الحد.
  if not private.bump_rate('search:' || v_me::text, 60, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  -- كلمة واحدة (الحالة الغالبة): LIKE واحد على النص المطبَّع.
  if position(' ' in v_norm) = 0 then
    return query
    select m.*
      from public.messages m
      join public.chat_members cm
        on cm.chat_id = m.chat_id and cm.user_id = v_me
     where m.chat_id = p_chat
       and m.deleted_at is null
       and m.seq > coalesce(cm.cleared_seq, 0)
       and public.ar_norm_digits(m.content) like '%' || v_norm || '%'
     order by m.seq desc
     limit v_limit;
    return;
  end if;

  -- أكتر من كلمة: tsquery بيطلب كل الكلمات (بأي ترتيب).
  return query
  select m.*
    from public.messages m
    join public.chat_members cm
      on cm.chat_id = m.chat_id and cm.user_id = v_me
   where m.chat_id = p_chat
     and m.deleted_at is null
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

commit;

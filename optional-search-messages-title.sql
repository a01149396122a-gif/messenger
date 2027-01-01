-- optional-search-messages-title.sql
-- تغيير دالة على السيرفر — محتاج موافقة قبل التطبيق.
--
-- ليه: search_messages بترجّع chat_title من chats.title، وده فاضي في
-- المحادثة الفردية (الاسم بيتحسب من الطرف التاني)، فكل نتايج البحث في
-- الفردية كانت بتظهر بعنوان «محادثة».
--
-- التغيير: نفس الدالة (patch_108) بالظبط، بس تعبير chat_title بقى
-- بيسقط لاسم الطرف التاني في الفردية. مفيش تغيير في التوقيع ولا في شكل
-- النتيجة، ولا في الخطة (الفروع بتقرأ نفس الصفوف؛ الاستعلام الفرعي بيشتغل
-- على صف واحد لكل نتيجة على الأكثر).
--
-- ملاحظة: نفس الحل اتعمل على العميل في هذه الحزمة (تعبية chat_title من
-- chat_list بعد البحث)، فالتغيير ده مش شرط لعرض العنوان صح — بيسدّ المكان
-- الصح على السيرفر لأي عميل تاني.

-- patch_108_search_messages_fast.sql
-- نفس دالة البحث العامة (search_messages) بشرط أسرع: كلمة واحدة = LIKE واحد
-- على النص المطبَّع (بيستخدم فهرس trigram من patch_105)، وأكتر من كلمة =
-- tsquery زي الأول.
--
-- ليه؟ القياس على الإنتاج (2026-12-21، 1575 رسالة / 1816 kB، EXPLAIN ANALYZE):
--
--   نفس استعلام الدالة بالجوائز (chat_members + chats + profiles، ترتيب
--   created_at، limit 30)، قبل التحسين:
--       Limit -> Sort -> Nested Loop -> Hash Join ... 14.735ms · 24 buffers
--   وبعده (LIKE واحد على النص المطبَّع + فهرس trigram من patch_105):
--       0.891ms · 10 buffers                                   (≈16× أسرع)
--
--   وقبل patch_105 (شرط OR على النص الخام، من غير فهرس ولا جوائز):
--       130.354ms · 81 buffers، ولما اتضاف الفهرس مع نفس الـOR: 123.408ms
--       (المخطِّط رفض الفهرس)، والـLIKE لوحده مع الفهرس: 0.017ms · 5 buffers.
--
-- الخلاصة: الـOR مع to_tsvector هو اللي كان بيمنع استخدام الفهرس، لأن كل
-- صف لازم يتحسب له tsvector. الفرعين اتفصلوا عشان كل واحد ياخد خطته.
--
-- ده بيحل محل الجسم اللي في patch_031d (اللي كان مسحوب من القاعدة قبل
-- التحسين). نفس التوقيع ونفس شكل النتيجة — العميل مش محتاج أي تغيير.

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

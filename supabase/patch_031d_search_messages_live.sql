-- patch_031d_search_messages_live.sql
-- الدالة العامة للبحث: أعلى N نتيجة في كل محادثات المستخدم.
--
-- ✅ التصحيح 2026-12-21: النسخة اللي كانت هنا (بارامترين: p_query وp_limit)
-- كانت **متأخرة عن الإنتاج**. الدالة الحية بتاخد ستة بارامترات:
--   p_query, p_limit, p_type, p_sender, p_from, p_to
-- العميل (searchAllMessages) كان بيبعت الستة من زمان، فإعادة بناء القاعدة من
-- الملف القديم كانت هتكسر فلترة البحث في قايمة المحادثات بالكامل (نداء لستة
-- بارامترات على دالة بتاعتها اتنين = PGRST202 «no matches in the schema cache»).
--
-- الجسم تحت **مسحوب من القاعدة نفسها**:
--   select pg_get_functiondef(oid) from pg_proc where proname = 'search_messages';
-- (2026-12-21، على مشروع الإنتاج mgfjceiordojeptwtspy). الفرق الوحيد عن
-- المخرَج هو تنسيق المسافات والأسطر؛ مفيش أي تغيير في المنطق.
--
-- الصلاحيات من information_schema.routine_privileges وقت السحب:
--   postgres:EXECUTE · authenticated:EXECUTE   (anon مالوش EXECUTE)
--
-- البارامترات الأربعة الزيادة اختيارية (افتراضيها null = من غير فلتر):
--   p_type   نوع الرسالة (text / image / file / voice ...)
--   p_sender كاتب الرسالة
--   p_from   من تاريخ (شامل)
--   p_to     لـ تاريخ (شامل)
--
-- ملاحظة: الدالة VOLATILE لأنها بتكتب صف في ميزانية المعدّل (private.bump_rate).
-- لو خلّيتها STABLE، PostgREST بيشغّلها في معاملة قراءة فقط وكل نداء بيفشل
-- بـ«cannot execute INSERT in a read-only transaction» (ده كان عيب patch_031c).
--
-- ⚠ الجسم تحت هو اللي كان حيًا وقت السحب. من 2026-12-21 بقى في
-- patch_108_search_messages_fast.sql نسخة أسرع بنفس التوقيع (14.735ms ←
-- 0.891ms): كلمة واحدة = LIKE واحد على النص المطبَّع، وأكتر من كلمة = tsquery.
-- الملف ده اتساب كسجل للسحب، والـpatch_108 هو اللي بيتطبق على قاعدة جديدة.
--
-- patch_029_search.sql أنشأ الدالة، وpatch_031c خلّاها VOLATILE وحط اسم
-- «حساب محذوف». البحث المقيّد بمحادثة واحدة في patch_105.

-- لازم النزول الأول: وجود النسختين (بارامترين + ستة بافتراضيات) بيخلّي
-- النداء بـp_query/p_limit غامض عند PostgREST (PGRST203).
drop function if exists public.search_messages(text, integer);

CREATE OR REPLACE FUNCTION public.search_messages(
  p_query text,
  p_limit integer DEFAULT 30,
  p_type text DEFAULT NULL::text,
  p_sender uuid DEFAULT NULL::uuid,
  p_from timestamp with time zone DEFAULT NULL::timestamp with time zone,
  p_to timestamp with time zone DEFAULT NULL::timestamp with time zone
)
RETURNS TABLE(
  message_id uuid,
  chat_id uuid,
  chat_title text,
  sender_id uuid,
  sender_name text,
  snippet text,
  created_at timestamp with time zone
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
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
     and (p_type is null or m.type = p_type)
     and (p_sender is null or m.sender_id = p_sender)
     and (p_from is null or m.created_at >= p_from)
     and (p_to is null or m.created_at <= p_to)
     and ( to_tsvector('simple', public.ar_norm(m.content)) @@ plainto_tsquery('simple', v_norm)
        or public.ar_norm(m.content) like '%' || v_norm || '%' )
   order by m.created_at desc
   limit v_limit;
end;
$function$;

revoke all on function public.search_messages(text, integer, text, uuid, timestamptz, timestamptz)
  from public, anon;
grant execute on function public.search_messages(text, integer, text, uuid, timestamptz, timestamptz)
  to authenticated;

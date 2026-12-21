-- patch_105_search_in_chat.sql
-- بحث في محادثة واحدة، بيرجّع صف الرسالة كامل، وبيحترم حد المسح (cleared_seq)
-- والرسايل المحذوفة.
--
-- ليه؟ `search_messages` العامة بترجّع أعلى N نتيجة في **كل** محادثات
-- المستخدم، والعميل كان بيفلتر منها على المحادثة المفتوحة. محادثة فيها
-- مطابقات كتير أو مطابقات قديمة كان أعلى N ما بيوصلها، فالبحث جواها يقول
-- «مفيش نتايج» وهو فيه. وكمان العميل كان بيعمل نداءين ورا بعض (الدالة،
-- بعدها جلب الصفوف بالـid) — هنا نداء واحد.
--
-- آمن يتعاد تشغيله.

begin;

-- تطبيع زايد فوق ar_norm: ar_norm الحية **ما بتحوّلش الأرقام** (اتأكدت
-- بالنداء عليها: '٠١٢٣٤٥٦٧٨٩' رجعت زي ما هي)، فـ«2024» و«٢٠٢٤» نصين
-- مختلفين عندها. الدالة دي بتضيف التحويل ده بعد التطبيع.
create or replace function public.ar_norm_digits(p_text text)
returns text
language sql
immutable
parallel safe
as $$
  select translate(
    public.ar_norm(p_text),
    '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
    '01234567890123456789'
  );
$$;

comment on function public.ar_norm_digits(text) is
  'ar_norm + تحويل الأرقام العربية-الهندية والفارسية للاتينية للبحث';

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

  return query
  select m.*
    from public.messages m
    join public.chat_members cm
      on cm.chat_id = m.chat_id and cm.user_id = v_me
   where m.chat_id = p_chat
     and m.deleted_at is null
     and m.seq > coalesce(cm.cleared_seq, 0)
     and (
       to_tsvector('simple', public.ar_norm_digits(m.content))
         @@ plainto_tsquery('simple', v_norm)
       or public.ar_norm_digits(m.content) like '%' || v_norm || '%'
     )
   order by m.seq desc
   limit v_limit;
end;
$function$;

revoke all on function public.search_messages_in_chat(text, uuid, integer)
  from public, anon;
grant execute on function public.search_messages_in_chat(text, uuid, integer)
  to authenticated;

-- ملاحظة عن السرعة (مش في الترحيل ده عن قصد): الـlike على نص مطبَّع مش
-- بيستخدم فهرس غير لو فيه expression index على ar_norm_digits(content).
-- ده بقى ممكن: ar_norm الحية `IMMUTABLE PARALLEL SAFE` (مقروءة من pg_proc
-- بتاريخ 2026-12-21)، فالدالة اللي فوق زيّها. الفهرس الجاهز للتطبيق بعد
-- قياس EXPLAIN ANALYZE (زي patch_085 — قياس قبل تحسين):
--
--   create extension if not exists pg_trgm;
--   create index if not exists messages_ar_norm_digits_trgm_idx
--     on public.messages using gin (public.ar_norm_digits(content) gin_trgm_ops);
--
-- ما اتحطش هنا لأن messages هي أكثر جدول بيتكتب فيه في التطبيق: GIN زيادة
-- بتكلّف وقت على كل INSERT، ومحدش قاس الفرق لسه. المقاس الحالي (خانة واحدة
-- في محادثة واحدة، آلاف الرسايل) مش محتاجه: الشغل على صفوف المحادثة بس عن
-- طريق فهرس chat_id.

commit;

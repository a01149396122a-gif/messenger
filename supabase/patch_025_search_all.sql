-- patch_025_search_all.sql
-- بحث في كل المحادثات من مكان واحد.
--
-- ليه دالة على السيرفر مش فلترة على الجهاز: العميل معاه آخر 100 رسالة
-- لكل محادثة بس (كاش)، فالبحث المحلي مش هيلاقي حاجة قديمة أصلًا. البحث
-- لازم يحصل على الداتابيز، والـ RLS هي اللي بتحدد إنت تشوف إيه.
--
-- security invoker مقصودة: مش عايزين دالة security definer تلف حوالين
-- سياسات messages. بالـ invoker، اللي مش عضو في محادثة مش هيشوف رسايلها
-- حتى لو النص مطابق.
--
-- من غير فهرس trigram: الحجم الحالي ما يستاهلش، و pg_trgm محتاج امتداد
-- ممكن ما يكونش مفعّل. لو الجدول كبر، الفهرس هو الخطوة الجاية:
--   create extension if not exists pg_trgm;
--   create index messages_content_trgm on public.messages using gin (content gin_trgm_ops);

begin;

create or replace function public.search_my_messages(p_query text, p_limit int default 30)
returns table (
  message_id uuid,
  chat_id uuid,
  chat_title text,
  sender_id uuid,
  content text,
  type text,
  seq bigint,
  created_at timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select m.id, m.chat_id, c.title, m.sender_id, m.content, m.type, m.seq, m.created_at
    from public.messages m
    join public.chats c on c.id = m.chat_id
   where m.deleted_at is null
     and coalesce(m.content, '') <> ''
     and length(btrim(coalesce(p_query, ''))) >= 2
     and m.content ilike '%' || btrim(p_query) || '%'
   order by m.created_at desc
   limit least(coalesce(p_limit, 30), 50);
$$;

revoke execute on function public.search_my_messages(text, int) from public, anon;
grant execute on function public.search_my_messages(text, int) to authenticated;

commit;

-- للتحقق بعد التطبيق:
--   select * from public.search_my_messages('كلمة', 5);
--   (بحساب مش عضو في محادثة، نفس الكلمة مش بترجّع رسايلها)

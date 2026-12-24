-- ============================================================
--  patch_146 — عارض محادثات المراجعة + سجل وصول (v3، الجزء السيرفر)
-- ============================================================
-- المالك/الفريق بيقدر يقرا محتوى أي محادثة للتحقق من بلاغ — **قراءة بس**،
-- وكل فتح بيتكتب في `admin_access_log` من جوّه الدالة نفسها، مش من
-- العميل، فمفيش طريقة تفتح محادثة من غير سطر.
--
-- اللي في الملف:
--   ١. `admin_access_log` — سجل الوصول (مفيش أي grant لـauthenticated).
--   ٢. `admin_chat_search(p_query, p_limit)` — بحث بالمحادثة أو بعضو
--      (اسم/رقم/يوزرنيم) + سبب الظهور، وبيكتب سطر سجل.
--   ٣. `admin_chat_messages(p_chat_id, p_before, p_limit)` — الرسائل من
--      الأحدث للأقدم (ترقيم بـp_before) مع بيانات الميديا، وبيكتب سطر سجل.
--   ٤. `admin_access_log_read(p_limit, p_before)` — قراءة السجل للمالك بس.
--
-- مش في الملف: أي كتابة على الرسائل، وأي منح مباشر على `messages` أو
-- `chat_members` لـauthenticated. كل حاجة من الدوال دي.
--
-- متطلبات: patch_128 (is_app_staff/is_app_owner).
-- آمن يتشغّل أكتر من مرة.
-- الرجوع: patch_146_admin_chat_viewer_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) سجل الوصول
--
-- مفيش سياسات ولا grants: الجدول بيتكتب ويتقرا من الدوال بس (definer).
-- حتى لو حد لقي الـanon key، مش قادر يقرا السجل ولا يزوّره.
-- ------------------------------------------------------------
create table if not exists public.admin_access_log (
  id           bigint generated always as identity primary key,
  staff_id     uuid references auth.users (id) on delete set null,
  action       text not null,
  target_type  text not null,
  target_id    uuid,
  target_label text,
  note         text,
  created_at   timestamptz not null default now()
);

comment on table public.admin_access_log is
  'سجل كل وصول إداري لمحتوى المستخدمين. بيتكتب من الدوال (security definer) بس، والقراءة للمالك.';

create index if not exists admin_access_log_created_idx
  on public.admin_access_log (created_at desc);
create index if not exists admin_access_log_target_idx
  on public.admin_access_log (target_type, target_id, created_at desc);
create index if not exists admin_access_log_staff_idx
  on public.admin_access_log (staff_id, created_at desc);

alter table public.admin_access_log enable row level security;
revoke all on public.admin_access_log from public, anon, authenticated;

-- ------------------------------------------------------------
-- ٢) بحث المحادثات
-- ------------------------------------------------------------
create or replace function public.admin_chat_search(
  p_query text default null,
  p_limit integer default 30
)
returns table (
  chat_id       uuid,
  kind          text,
  title         text,
  members_count bigint,
  last_activity timestamptz,
  reason        text
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_q     text := nullif(btrim(coalesce(p_query, '')), '');
  v_limit integer := least(greatest(coalesce(p_limit, 30), 1), 100);
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;

  insert into public.admin_access_log
    (staff_id, action, target_type, target_id, target_label, note)
  values (
    auth.uid(), 'chat_search', 'search', null,
    left(coalesce(v_q, '(كل المحادثات)'), 120),
    'بحث إداري في المحادثات'
  );

  return query
  select c.id,
         case when c.type = 'group' then 'group' else 'direct' end,
         coalesce(
           nullif(c.title, ''),
           (
             select string_agg(
                      coalesce(nullif(p.display_name, ''), p.username),
                      ' · ' order by p.username)
               from public.chat_members cm
               join public.profiles p on p.id = cm.user_id
              where cm.chat_id = c.id
           ),
           'محادثة'
         ),
         (select count(*) from public.chat_members cm where cm.chat_id = c.id),
         c.last_message_at,
         case
           when v_q is not null and c.title ilike '%' || v_q || '%'
             then 'اسم المحادثة'
           when exists (
             select 1
               from public.chat_members cm
               join public.profiles p on p.id = cm.user_id
              where cm.chat_id = c.id
                and (p.display_name ilike '%' || v_q || '%'
                     or p.username ilike '%' || v_q || '%')
           ) then 'اسم عضو'
           when exists (
             select 1
               from public.chat_members cm
               join auth.users u on u.id = cm.user_id
              where cm.chat_id = c.id
                and v_q is not null
                and u.phone ilike '%' || v_q || '%'
           ) then 'رقم عضو'
           else 'أحدث المحادثات'
         end
    from public.chats c
   where v_q is null
      or c.title ilike '%' || v_q || '%'
      or exists (
        select 1
          from public.chat_members cm
          join public.profiles p on p.id = cm.user_id
         where cm.chat_id = c.id
           and (p.display_name ilike '%' || v_q || '%'
                or p.username ilike '%' || v_q || '%')
      )
      or exists (
        select 1
          from public.chat_members cm
          join auth.users u on u.id = cm.user_id
         where cm.chat_id = c.id
           and u.phone ilike '%' || v_q || '%'
      )
   order by c.last_message_at desc
   limit v_limit;
end;
$$;

comment on function public.admin_chat_search(text, integer) is
  'بحث الإدارة في المحادثات (اسم المحادثة أو عضو باسمه/يوزرنيمه/رقمه) مع سبب الظهور. بيكتب سطر في admin_access_log.';

revoke all on function public.admin_chat_search(text, integer) from public, anon;
grant execute on function public.admin_chat_search(text, integer) to authenticated;

-- ------------------------------------------------------------
-- ٣) رسائل محادثة (قراءة فقط)
--
-- الترتيب من الأحدث للأقدم، والصفحة اللي بعدها بتتبعت بـp_before =
-- أقدم created_at في الصفحة الحالية.
-- ------------------------------------------------------------
create or replace function public.admin_chat_messages(
  p_chat_id uuid,
  p_before  timestamptz default null,
  p_limit   integer default 50
)
returns table (
  message_id    uuid,
  sender_id     uuid,
  sender_name   text,
  sender_username text,
  created_at    timestamptz,
  body          text,
  message_type  text,
  media_path    text,
  media_bucket  text,
  media_mime    text,
  thumb_path    text,
  duration_ms   integer,
  is_sticker    boolean,
  deleted_at    timestamptz
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_label text;
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;
  if p_chat_id is null then
    raise exception 'محادثة غير معروفة';
  end if;

  select coalesce(nullif(c.title, ''), 'محادثة')
    into v_label
    from public.chats c
   where c.id = p_chat_id;

  if v_label is null then
    raise exception 'المحادثة مش موجودة';
  end if;

  insert into public.admin_access_log
    (staff_id, action, target_type, target_id, target_label, note)
  values (
    auth.uid(), 'chat_open', 'chat', p_chat_id, left(v_label, 120),
    'فتح محادثة للمراجعة'
  );

  return query
  select m.id,
         m.sender_id,
         coalesce(nullif(p.display_name, ''), p.username, 'مستخدم'),
         p.username,
         m.created_at,
         m.content,
         m.type,
         m.metadata ->> 'path',
         case when m.type = 'sticker' then 'stickers' else 'chat-media' end,
         m.metadata ->> 'mime',
         m.metadata ->> 'thumb',
         case
           when (m.metadata ->> 'duration_ms') ~ '^[0-9]{1,9}$'
             then (m.metadata ->> 'duration_ms')::integer
           else null
         end,
         (m.type = 'sticker'),
         m.deleted_at
    from public.messages m
    left join public.profiles p on p.id = m.sender_id
   where m.chat_id = p_chat_id
     and (p_before is null or m.created_at < p_before)
   order by m.created_at desc, m.seq desc
   limit v_limit;
end;
$$;

comment on function public.admin_chat_messages(uuid, timestamptz, integer) is
  'رسائل محادثة للمراجعة (قراءة فقط، الأحدث للأقدم) مع بيانات الميديا. بيكتب سطر في admin_access_log.';

revoke all on function public.admin_chat_messages(uuid, timestamptz, integer) from public, anon;
grant execute on function public.admin_chat_messages(uuid, timestamptz, integer) to authenticated;

-- ------------------------------------------------------------
-- ٤) قراءة سجل الوصول (مالك بس)
-- ------------------------------------------------------------
create or replace function public.admin_access_log_read(
  p_limit  integer default 100,
  p_before timestamptz default null
)
returns table (
  id           bigint,
  staff_id     uuid,
  staff_name   text,
  action       text,
  target_type  text,
  target_id    uuid,
  target_label text,
  note         text,
  created_at   timestamptz
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 100), 1), 300);
begin
  if not public.is_app_owner() then
    raise exception 'سجل الوصول للمالك بس';
  end if;

  return query
  select l.id,
         l.staff_id,
         coalesce(nullif(p.display_name, ''), p.username, '—'),
         l.action,
         l.target_type,
         l.target_id,
         l.target_label,
         l.note,
         l.created_at
    from public.admin_access_log l
    left join public.profiles p on p.id = l.staff_id
   where p_before is null or l.created_at < p_before
   order by l.created_at desc
   limit v_limit;
end;
$$;

comment on function public.admin_access_log_read(integer, timestamptz) is
  'آخر عمليات الوصول الإداري (بحث/فتح محادثة) — للمالك بس.';

revoke all on function public.admin_access_log_read(integer, timestamptz) from public, anon;
grant execute on function public.admin_access_log_read(integer, timestamptz) to authenticated;

commit;

-- التحقق بعد التطبيق:
--   -- ١) غير الـstaff
--   select * from public.admin_chat_search('x');        -- ERROR: مش من فريق الإدارة
--   -- ٢) كـstaff
--   select * from public.admin_chat_search('منى', 10);
--   select * from public.admin_chat_messages('<chat-uuid>', null, 50);
--   -- ٣) كل نداء له سطر
--   select count(*) from public.admin_access_log;        -- زاد بعداد كل نداء
--   -- ٤) الترقيم
--   select created_at from public.admin_chat_messages('<chat-uuid>', null, 1);
--   select * from public.admin_chat_messages('<chat-uuid>', '<created_at>', 50);  -- الأقدم
--   -- ٥) السجل للمالك بس
--   select * from public.admin_access_log_read(20, null);

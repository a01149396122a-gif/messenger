-- patch_137_group_send_permission.sql
-- «من يقدر يبعت» في المجموعات: كل المشاركين / المشرفين فقط.
-- NOT APPLIED — الملف بس، للمراجعة والتطبيق من وكيل Supabase.
--
-- الشكل:
--   * عمود `chats.send_permission` بقيمتين بس: 'all' (الافتراضي، يعني كل
--     سلوك التطبيق الحالي زي ما هو) و'admins'.
--   * `chat_send_allowed(chat)` بترجّع هل الكتابة مسموحة للعضو ده دلوقتي،
--     و`chat_can_write` بتبقى = الدور يسمح **و** الإعداد يسمح. السياسة
--     `messages_insert_writer` بتنادي `chat_can_write` أصلًا، فمفيش سياسة
--     بتتغيّر ومفيش قاعدة قديمة بتتشال.
--   * `set_chat_send_permission(p_chat, p_mode)` — المشرف/المالك بس،
--     وبتكتب رسالة نظام في المحادثة (زي patch_107).
--   * `chat_list` بترجع عمود زيادة في الآخر بس. العميل بيقرا `select()`
--     فالأعمدة القديمة ما بتتأثرش، والكلاينت الأقدم بيتجاهل العمود.
--
-- توافق: لو الترحيل ده ما اتطبّقش، العميل مش بيعرض صف «من يقدر يبعت» خالص
-- (بيقرا `send_permission` من الـview؛ مش موجود = null = مفيش صف).
--
-- آمن يتشغّل أكتر من مرة: `add column if not exists` + `create or replace`،
-- والقيد بيتضاف جوه بلوك بيتأكد إنه مش موجود.

begin;

-- ------------------------------------------------------------
-- ١) العمود
-- ------------------------------------------------------------
alter table public.chats
  add column if not exists send_permission text not null default 'all';

comment on column public.chats.send_permission is
  'مين يقدر يبعت رسايل في المجموعة: all = كل المشاركين، admins = المشرفين '
  'والمالك بس. مش مستخدم في المحادثات الفردية.';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.chats'::regclass
       and conname = 'chats_send_permission_check'
  ) then
    alter table public.chats
      add constraint chats_send_permission_check
      check (send_permission in ('all', 'admins'));
  end if;
end;
$$;

-- ------------------------------------------------------------
-- ٢) رسالة النظام (نفس تعريف patch_107 بالحرف)
--
-- الباتش ده مستقل: لو patch_107 لسه ما اتطبّقش، الدالة بتتعمل هنا؛ ولو
-- اتطبّق، `create or replace` بيكتب نفس الجسم فمفيش فرق.
-- ------------------------------------------------------------
create or replace function public.post_group_system_message(
  p_chat  uuid,
  p_actor uuid,
  p_text  text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_chat is null or p_actor is null then
    return;
  end if;
  if coalesce(trim(p_text), '') = '' then
    return;
  end if;

  perform set_config('app.system_message', 'on', true);
  insert into public.messages (chat_id, sender_id, content, type)
  values (p_chat, p_actor, left(trim(p_text), 4000), 'system');
  perform set_config('app.system_message', 'off', true);
exception when others then
  perform set_config('app.system_message', 'off', true);
  raise warning 'group system message failed for chat %: %', p_chat, sqlerrm;
end;
$$;

revoke execute on function public.post_group_system_message(uuid, uuid, text)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- ٣) هل الكتابة مسموحة للعضو ده في المحادثة دي؟
--
-- الفردية: دايماً true (مفيش إعداد زي ده).
-- المجموعة: 'all' → كل الأعضاء، 'admins' → المشرف والمالك بس.
-- أي دور تاني (أو مش عضو) بيتحسب في `chat_can_write` زي الأول.
-- ------------------------------------------------------------
create or replace function public.chat_send_allowed(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (
      select case
        when c.type <> 'group' then true
        when c.send_permission = 'admins' then
          public.chat_role(p_chat) in ('owner', 'admin')
        else true
      end
      from public.chats c
      where c.id = p_chat
    ),
    false
  );
$$;

revoke execute on function public.chat_send_allowed(uuid) from public, anon;
grant  execute on function public.chat_send_allowed(uuid) to authenticated;

-- `chat_can_write` بتتنادى من السياسة `messages_insert_writer` (ومعاها
-- دوال الكتابة زي الإشارات)، فإضافة الشرط هنا بتغطي كل مسارات الإرسال من
-- غير ما نلمس أي سياسة.
create or replace function public.chat_can_write(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    public.chat_role(p_chat) in ('owner', 'admin', 'member')
      and public.chat_send_allowed(p_chat),
    false
  );
$$;

revoke execute on function public.chat_can_write(uuid) from public, anon;
grant  execute on function public.chat_can_write(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) تغيير الإعداد
-- ------------------------------------------------------------
create or replace function public.set_chat_send_permission(
  p_chat uuid,
  p_mode text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_type text;
  v_old  text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if p_mode is null or p_mode not in ('all', 'admins') then
    raise exception 'bad mode';
  end if;

  select c.type, c.send_permission into v_type, v_old
    from public.chats c
   where c.id = p_chat
   for update;
  if v_type is null then raise exception 'chat not found'; end if;
  if v_type <> 'group' then raise exception 'groups only'; end if;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;

  -- نفس القيمة = مفيش تغيير ومفيش رسالة نظام.
  if v_old = p_mode then return; end if;

  update public.chats set send_permission = p_mode where id = p_chat;

  perform public.post_group_system_message(
    p_chat,
    v_me,
    case
      when p_mode = 'admins' then 'غيّر إعداد الرسايل: المشرفين بس'
      else 'غيّر إعداد الرسايل: كل المشاركين'
    end
  );
end;
$$;

revoke execute on function public.set_chat_send_permission(uuid, text)
  from public, anon;
grant  execute on function public.set_chat_send_permission(uuid, text)
  to authenticated;

-- ------------------------------------------------------------
-- ٥) العمود في chat_list (آخر الأعمدة — create or replace view بيرفض
--    تغيير ترتيب الأعمدة القديمة)
-- ------------------------------------------------------------
create or replace view public.chat_list
with (security_invoker = true) as
select
  c.id,
  c.type,
  c.title,
  c.photo_url,
  c.direct_key,
  c.seq,
  case
    when c.seq <= coalesce(m.cleared_seq, 0) then ''::text
    when exists (
      select 1 from public.messages lm
       where lm.chat_id = c.id and lm.seq = c.seq
         and lm.expires_at is not null and lm.expires_at <= now()
    ) then ''::text
    else c.last_message_text
  end as last_message_text,
  c.last_message_at,
  c.last_sender_id,
  m.role as my_role,
  (
    select coalesce(json_agg(json_build_object(
      'user_id', cm.user_id,
      'role', cm.role,
      'username', p.username,
      'display_name', p.display_name,
      'avatar_url', p.avatar_url,
      'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end
    )), '[]'::json)
      from public.chat_members cm
      left join public.profiles p on p.id = cm.user_id
     where cm.chat_id = c.id
  ) as members,
  m.last_read_seq as my_last_read_seq,
  greatest(c.seq - coalesce(m.last_read_seq, 0), 0) as unread_count,
  (
    select min(cm2.last_read_seq)
      from public.chat_members cm2
     where cm2.chat_id = c.id
       and cm2.user_id <> (select auth.uid())
  ) as group_min_read_seq,
  c.disappearing_seconds,

  -- ------- جديد في patch_109 (آخر الأعمدة) -------
  m.pinned_at,
  m.muted_until,
  m.archived_at,
  greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) as my_read_anchor_seq,
  case
    when greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) < c.seq
      then greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) + 1
    else 0
  end as first_unread_seq,
  greatest(
    c.seq - greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)),
    0
  ) as unread_after_clear,

  -- ------- جديد في patch_137 (آخر عمود) -------
  -- مين يقدر يبعت في المجموعة. للفردية القيمة مش مستخدمة (الفردية
  -- مالهاش إعداد زي ده)، والكلاينت بيعرض الصف للمجموعات بس.
  c.send_permission
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid());
commit;

-- ============================================================
-- للتحقق بعد التطبيق (قراءة بس):
--
--   -- ١) العمود موجود وبقيمته الافتراضية
--   select column_default, is_nullable
--     from information_schema.columns
--    where table_schema = 'public' and table_name = 'chats'
--      and column_name = 'send_permission';
--
--   -- ٢) الإعداد ظاهر في القايمة
--   select id, type, send_permission from public.chat_list limit 5;
--
--   -- ٣) مجموعة «المشرفين بس»: عضو عادي بياخد false، المشرف true
--   --    (غيّر <chat-uuid> بمعرّف محادثة عندك)
--   select public.chat_can_write('<chat-uuid>'::uuid);
--
--   -- ٤) النداء من مش مشرف لازم يفشل بـ admins only
--   select public.set_chat_send_permission('<chat-uuid>'::uuid, 'admins');
-- ============================================================

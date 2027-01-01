-- patch_143_group_add_permission.sql
-- «من يقدر يضيف أعضاء» في المجموعات: كل المشاركين / المشرفين فقط.
-- NOT APPLIED — الملف بس، للمراجعة والتطبيق من وكيل Supabase.
--
-- نفس شكل patch_137 بالحرف، بفرق واحد مهم:
--   * **الافتراضي `admins`** مش `all`، لأن ده سلوك التطبيق الحالي:
--     `add_chat_member` بترفض غير المشرف بـ`admins only`. لو الافتراضي
--     كان `all` كان الترحيل بيفتح الإضافة لكل الأعضاء من غير ما حد يطلب.
--   * `chat_add_allowed(chat)` بترجّع هل العضو ده يقدر يضيف، و
--     `add_chat_member` بقت تشترطها بدل `chat_is_admin` المباشر. باقي
--     الحراس زي ما هي (جروب بس، ٥٠ عضو، المستخدم موجود، invite_required).
--   * `set_chat_add_permission(p_chat, p_mode)` — المشرف/المالك بس،
--     وبتكتب رسالة نظام زي patch_107.
--   * `chat_list` بترجع عمود زيادة في الآخر بس.
--
-- توافق: لو الترحيل ما اتطبّقش، الكلاينت مابيعرضش صف «من يقدر يضيف أعضاء»
-- (بيقرا `add_permission` من الـview؛ مش موجود = null = مفيش صف).
--
-- آمن يتشغّل أكتر من مرة: `add column if not exists` + `create or replace`،
-- والقيد بيتضاف جوه بلوك بيتأكد إنه مش موجود.

begin;

-- ------------------------------------------------------------
-- ١) العمود
-- ------------------------------------------------------------
alter table public.chats
  add column if not exists add_permission text not null default 'admins';

comment on column public.chats.add_permission is
  'مين يقدر يضيف أعضاء للمجموعة: admins = المشرفين والمالك (سلوك ما قبل '
  'patch_143)، all = كل المشاركين. مش مستخدم في المحادثات الفردية.';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.chats'::regclass
       and conname = 'chats_add_permission_check'
  ) then
    alter table public.chats
      add constraint chats_add_permission_check
      check (add_permission in ('all', 'admins'));
  end if;
end;
$$;

-- ------------------------------------------------------------
-- ٢) رسالة النظام (نفس تعريف patch_107)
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
-- ٣) هل العضو ده يقدر يضيف؟
-- ------------------------------------------------------------
create or replace function public.chat_add_allowed(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (
      select case
        when c.type <> 'group' then false
        when c.add_permission = 'all' then
          public.chat_role(p_chat) in ('owner', 'admin', 'member')
        else public.chat_role(p_chat) in ('owner', 'admin')
      end
      from public.chats c
      where c.id = p_chat
    ),
    false
  );
$$;

revoke execute on function public.chat_add_allowed(uuid) from public, anon;
grant  execute on function public.chat_add_allowed(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) `add_chat_member` — نفس نسخة patch_107 بالحرف، والفرق الوحيد إن
--    الحارس بقى `chat_add_allowed` بدل `chat_is_admin`. ده اللي بيخلي
--    الإعداد يتحكم في الإضافة، وكل باقي القواعد ما اتلمستش.
-- ------------------------------------------------------------
create or replace function public.add_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_type text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  select type into v_type from public.chats where id = p_chat for update;
  if not public.chat_add_allowed(p_chat) then raise exception 'admins only'; end if;
  if v_type is distinct from 'group' then raise exception 'groups only'; end if;
  if not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'user not found';
  end if;
  if (select count(*) from public.chat_members where chat_id = p_chat) >= 50 then
    raise exception 'chat is full';
  end if;

  insert into public.chat_members (chat_id, user_id, role)
  values (p_chat, p_user, 'member')
  on conflict do nothing;

  if found then
    perform public.post_group_system_message(
      p_chat,
      v_me,
      'أضاف ' || public.group_member_name(p_user)
    );
  end if;
end;
$$;

revoke execute on function public.add_chat_member(uuid, uuid) from public, anon;
grant  execute on function public.add_chat_member(uuid, uuid) to authenticated;

-- ------------------------------------------------------------
-- ٥) تغيير الإعداد
-- ------------------------------------------------------------
create or replace function public.set_chat_add_permission(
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

  select c.type, c.add_permission into v_type, v_old
    from public.chats c
   where c.id = p_chat
   for update;
  if v_type is null then raise exception 'chat not found'; end if;
  if v_type <> 'group' then raise exception 'groups only'; end if;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;

  if v_old = p_mode then return; end if;

  update public.chats set add_permission = p_mode where id = p_chat;

  perform public.post_group_system_message(
    p_chat,
    v_me,
    case
      when p_mode = 'all' then 'غيّر إعداد الإضافة: كل المشاركين'
      else 'غيّر إعداد الإضافة: المشرفين بس'
    end
  );
end;
$$;

revoke execute on function public.set_chat_add_permission(uuid, text)
  from public, anon;
grant  execute on function public.set_chat_add_permission(uuid, text)
  to authenticated;

-- ------------------------------------------------------------
-- ٦) العمود في chat_list (آخر الأعمدة)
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
  c.send_permission,

  -- ------- جديد في patch_143 (آخر عمود) -------
  -- مين يقدر يضيف أعضاء للمجموعة. للفردية مش مستخدم.
  c.add_permission
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid());
commit;

-- ============================================================
-- للتحقق بعد التطبيق (قراءة بس):
--
--   -- ١) العمود موجود وافتراضيه admins (يعني السلوك القديم)
--   select column_default, is_nullable
--     from information_schema.columns
--    where table_schema = 'public' and table_name = 'chats'
--      and column_name = 'add_permission';
--
--   -- ٢) الإعداد ظاهر في القايمة
--   select id, type, add_permission from public.chat_list limit 5;
--
--   -- ٣) مجموعة «المشرفين بس»: عضو عادي بيرمي admins only
--   select public.add_chat_member('<chat-uuid>'::uuid, '<user-uuid>'::uuid);
--
--   -- ٤) النداء من مش مشرف على الإعداد نفسه لازم يفشل
--   select public.set_chat_add_permission('<chat-uuid>'::uuid, 'all');
-- ============================================================

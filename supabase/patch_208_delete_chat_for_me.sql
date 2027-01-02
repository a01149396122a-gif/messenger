-- patch_208_delete_chat_for_me.sql
--
-- «حذف الدردشة» في الفردي كان بيستخدم `archived_at` عشان يخفي المحادثة من
-- القايمة. الأرشفة مش حذف: المحادثة كانت بتظهر في «المؤرشفة» وبند المنيو
-- يبقى «إعادة فتح الدردشة». المستخدم بيسأل «فين المحادثة اللي مسحتها؟».
--
-- الحل: عمود `hidden_at` مستقل على العضوية. الحذف الفردي = مسح الرسايل
-- عندي (`cleared_seq`) + إخفاء من القايمة. الإخفاء بيرتفع لوحده أول ما
-- رسالة جديدة توصل من الطرف التاني (تريجر على `messages`)، والمحادثة
-- ترجع بقايمة فاضية زي واتساب.
--
-- رجوع: patch_208_delete_chat_for_me_ROLLBACK.sql

begin;

alter table public.chat_members
  add column if not exists hidden_at timestamptz;

comment on column public.chat_members.hidden_at is
  'المستخدم حذف المحادثة من قايمته. null = ظاهرة. شخصي: مش بيتشارك، وبيترجع null أول رسالة جديدة من الطرف التاني.';

create index if not exists chat_members_user_hidden_idx
  on public.chat_members (user_id, hidden_at);

-- ---------- ١) الـview: نفس نص patch_205 + شرط الإخفاء ----------
-- (العمود `hidden_at` نفسه مش بيتعرض — القايمة مش محتاجاه، والفلترة
--  في الـjoin كفاية. عرضه كان هيوسّع العقد مع الكلاينت بلا داعي.)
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
      'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end,
      -- patch_205: آخر seq **وصل** لجهاز العضو (بيتحدّث من patch_063b/085).
      -- العميل محتاجه عشان يعرض ✓✓ رمادي قبل القراءة زي واتساب.
      'last_delivered_seq', cm.last_delivered_seq,
      -- جديد في patch_173: الحساب التجاري. الكلاينت بيقرا الأربعة دول من
      -- قايمة الأعضاء، فالكارت بيظهر من غير نداء زيادة عند فتح المحادثة.
      -- الاسم `business_verified` مش `is_verified`: في الداتابيز دالة
      -- `is_verified()` لتأكيد الإيميل، والاسم المشترك بيلبّس القارئ
      -- والاستعلام. العمود نفسه في الجدول اسمه `is_verified`.
      'is_business', (bp.user_id is not null),
      'business_name', bp.business_name,
      'business_phone', bp.phone,
      'business_verified', coalesce(bp.is_verified, false)
    )), '[]'::json)
      from public.chat_members cm
      left join public.profiles p on p.id = cm.user_id
      left join public.business_profiles bp on bp.user_id = cm.user_id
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
  c.add_permission,

  -- ------- جديد في patch_152 (آخر عمود) -------
  -- نوع آخر رسالة، بنفس قواعد إخفاء last_message_text فوق: محادثة ممسوحة
  -- أو آخر رسالة منتهية → null، عشان الكلاينت ما يكتبش «صورة» مكان
  -- «ابدأ الكلام».
  case
    when c.seq <= coalesce(m.cleared_seq, 0) then null::text
    when exists (
      select 1 from public.messages lm
       where lm.chat_id = c.id and lm.seq = c.seq
         and lm.expires_at is not null and lm.expires_at <= now()
    ) then null::text
    else c.last_message_type
  end as last_message_type,
  c.is_saved
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid())
 and m.hidden_at is null;

create or replace function public.delete_chat_for_me(p_chat uuid)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_seq bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  select seq into v_seq from public.chats where id = p_chat;

  update public.chat_members
     set cleared_seq = greatest(coalesce(cleared_seq, 0), coalesce(v_seq, 0)),
         hidden_at   = now(),
         archived_at = null
   where chat_id = p_chat and user_id = v_me;

  return true;
end;
$$;

revoke execute on function public.delete_chat_for_me(uuid) from public, anon;
grant  execute on function public.delete_chat_for_me(uuid) to authenticated;

-- ---------- ٣) رسالة جديدة بترجّع المحادثة ----------
create or replace function private.unhide_chat_on_new_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.chat_members
     set hidden_at = null
   where chat_id = new.chat_id
     and user_id <> new.sender_id
     and hidden_at is not null;
  return new;
end;
$$;

drop trigger if exists messages_unhide_chat on public.messages;
create trigger messages_unhide_chat
  after insert on public.messages
  for each row execute function private.unhide_chat_on_new_message();

commit;

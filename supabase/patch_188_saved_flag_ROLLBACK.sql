-- patch_188_saved_flag_ROLLBACK.sql
--
-- رجوع patch_188. الترتيب: الوظايف الأول، بعدين الـview، بعدين العمود.
-- ملاحظة: العمود بيتشال، فأي صف اتعلّم في الـbackfill بيرجع لقيمته
-- الأصلية تلقائيًا (العمود كله بيختفي).

begin;

-- ١) الحماية: التريجر بيتشال (مفيش دالة اتغيّرت عشان ترجع)
drop trigger if exists chat_members_no_saved on public.chat_members;
drop function if exists public.tg_block_saved_chat_member();

-- ٢) ensure_saved_chat ترجع لنسخة patch_160
create or replace function public.ensure_saved_chat()
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_title text := 'الرسائل المحفوظة';
  v_chat  uuid;
begin
  if v_me is null then
    raise exception 'not signed in';
  end if;
  if not public.is_verified() then
    raise exception 'لازم تأكد إيميلك الأول';
  end if;

  select c.id
    into v_chat
    from public.chats c
   where c.type = 'group'
     and c.title = v_title
     and exists (
       select 1 from public.chat_members m
        where m.chat_id = c.id and m.user_id = v_me
     )
     and (
       select count(*) from public.chat_members m2 where m2.chat_id = c.id
     ) = 1
   order by c.created_at
   limit 1;

  if v_chat is not null then
    return v_chat;
  end if;

  insert into public.chats (type, title, created_by, last_message_at)
  values ('group', v_title, v_me, now())
  returning id into v_chat;

  insert into public.chat_members (chat_id, user_id, role)
  values (v_chat, v_me, 'owner');

  return v_chat;
end;
$$;

-- ٣) الـview ترجع لنص patch_173 بالحرف (بدون is_saved).
--    لازم قبل حذف العمود.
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
  end as last_message_type
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid());;

-- ٤) العمود
alter table public.chats drop column if exists is_saved;

commit;

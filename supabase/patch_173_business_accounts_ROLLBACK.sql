-- ============================================================
-- patch_173_business_accounts_ROLLBACK.sql
-- DATE:       2026-12-28
-- STATUS:     DRAFT (بيتطبّق بس لو الباتش اتطبّق)
-- ROLLBACK:   رجوع patch_173_business_accounts.sql
-- ============================================================
-- يرجّع chat_list لتعريف patch_152، وبعدها يشيل الجدول والدالة.
-- الترتيب مهم: الـview بيقرا من الجدول، فلازم يترجع قبله.
-- البيانات بتضيع (كل الحسابات التجارية). آمن يتشغّل أكتر من مرة.
-- ============================================================
begin;

-- chat_list من غير حقول الحساب التجاري — نفس تعريف patch_152 بالحرف.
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
  on m.chat_id = c.id and m.user_id = (select auth.uid());


-- الجدول الأول: التريجر بتاعه بيموت معاه، وبعد كده الدالة مايبقاش ليها
-- تابع. (لو الدالة اتشالت الأول، التريجر بيمنعها.)
drop table if exists public.business_profiles;
drop function if exists public.fn_protect_business_verified();

commit;

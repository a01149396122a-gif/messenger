-- patch_188_saved_flag.sql
--
-- المشكلة (٣١ ديسمبر): «الرسائل المحفوظة» مخزّنة كجروب بنوع `group`، ومفيش
-- أي علامة على السيرفر بتقول إنها محفوظات. النتيجة:
--   * `add_chat_member` بتقبل إضافة عضو لمحادثات المحفوظات (نوعها group
--     وصاحبها admin)، وبعد الإضافة `is_chat_member` بتفتح للعضو الجديد كل
--     الرسايل اللي الشخص حفظها لنفسه — تسريب بيانات.
--   * كل مكان في العميل بيفرّق بين جروب ومحفوظات بيعملها بمقارنة العنوان
--     (`SavedChat.isSaved`)، والعنوان مش إشارة موثوقة.
--
-- الحل: عمود `is_saved` على `chats`، وتلاتة تغييرات:
--   ١) العمود + عرضه في `chat_list` (العمود الجديد آخر قايمة الـselect،
--      لأن `create or replace view` بيرفض تغيير ترتيب الأعمدة).
--   ٢) `ensure_saved_chat` بتحط العلامة لما تنشئ، وبتصلّح صف قديم لو لقيته.
--   ٣) تريجر على `chat_members` بيمنع أي إضافة لمحادثة `is_saved = true`
--      (من غير إعادة تعريف أي دالة موجودة — شوف التعليق جوه).
--
-- تعبئة الصفوف الموجودة في ملف منفصل (`backfill_188_saved_chats.sql` — سكربت بيانات مش باتش)
-- عشان تتشغّل بعد مراجعة العدد.
--
-- الرجوع: `patch_188_saved_flag_ROLLBACK.sql`.

begin;

-- ١) العمود
alter table public.chats add column if not exists is_saved boolean not null default false;

-- ٢) الـview: نفس نص patch_173 بالحرف + `c.is_saved` في الآخر.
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
  end as last_message_type,
  c.is_saved
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid());

-- ٣) المحفوظات بتحمل علامتها من لحظة الإنشاء.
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

  -- موجودة خلاص؟ محادثة معلّمة محفوظات، أو (لصف قديم لسه مااتعبّاش)
  -- جروب عنوانه المحفوظات وعضيته الوحيدة أنا.
  select c.id
    into v_chat
    from public.chats c
   where c.type = 'group'
     and (
       c.is_saved
       or (
         c.title = v_title
         and exists (
           select 1 from public.chat_members m
            where m.chat_id = c.id and m.user_id = v_me
         )
         and (
           select count(*) from public.chat_members m2 where m2.chat_id = c.id
         ) = 1
       )
     )
     and exists (
       select 1 from public.chat_members m3
        where m3.chat_id = c.id and m3.user_id = v_me
     )
   order by c.created_at
   limit 1;

  if v_chat is not null then
    -- صف قديم اتلقى بالعنوان: بيتعلّم دلوقتي، فمش محتاج الـbackfill.
    update public.chats set is_saved = true
     where id = v_chat and is_saved is not true;
    return v_chat;
  end if;

  insert into public.chats (type, title, created_by, last_message_at, is_saved)
  values ('group', v_title, v_me, now(), true)
  returning id into v_chat;

  insert into public.chat_members (chat_id, user_id, role)
  values (v_chat, v_me, 'owner');

  return v_chat;
end;
$$;

revoke execute on function public.ensure_saved_chat() from public, anon;
grant  execute on function public.ensure_saved_chat() to authenticated;

comment on function public.ensure_saved_chat() is
  'محادثة «الرسائل المحفوظة» للمستخدم الحالي (جروب بعضو واحد، is_saved = true)، بتنشئها مرة واحدة وبترجّعها بعد كده.';

-- ٤) الحماية الحقيقية: مفيش عضو يتضاف لمحادثات المحفوظات.
--
-- **تريجر، مش إعادة تعريف `add_chat_member`.** الدالة الحيّة على القاعدة
-- فيها حاجات (حائط الدعوة، قفل الصف، رسالة النظام، سقف الأعضاء) اللي
-- مش في النسخة اللي في الريبو — إعادة تعريفها من نسخة قديمة بترجّع
-- شغل شغال لورا. التريجر بيقفل المسار كله (الدالة، `create_group_chat`،
-- وأي insert مباشر) من غير ما يلمس أي دالة موجودة.
--
-- الاستثناء الوحيد: إنشاء المحفوظات نفسها — `ensure_saved_chat` بتعمل
-- صف المحادثة وبعده صف المالك، فلحظة إدخال المالك المحادثة لسه من غير
-- أعضاء. الشرط `exists (...)` بيسمح بالحالة دي وبيمنع أي إضافة بعدها.
create or replace function public.tg_block_saved_chat_member()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if coalesce((select c.is_saved from public.chats c where c.id = new.chat_id), false)
     and exists (
       select 1 from public.chat_members m where m.chat_id = new.chat_id
     ) then
    raise exception 'saved chat';
  end if;
  return new;
end;
$$;

drop trigger if exists chat_members_no_saved on public.chat_members;
create trigger chat_members_no_saved
  before insert on public.chat_members
  for each row execute function public.tg_block_saved_chat_member();

revoke execute on function public.tg_block_saved_chat_member() from public, anon, authenticated;

commit;

-- للتحقق بعد التشغيل:
--   select count(*) from information_schema.columns
--    where table_schema='public' and table_name='chats' and column_name='is_saved';  -- 1
--   select count(*) from pg_trigger
--    where tgrelid='public.chat_members'::regclass and tgname='chat_members_no_saved';  -- 1

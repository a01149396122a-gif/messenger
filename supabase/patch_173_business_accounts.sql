-- ============================================================
-- patch_173_business_accounts.sql
-- DATE:       2026-12-28
-- STATUS:     DRAFT (الكود جاهز ومستني التطبيق)
-- DEPENDS_ON: patch_152 (تعريف chat_list)
-- TOUCHES:    public.business_profiles (جديد)
--             public.fn_protect_business_verified() (جديد)
--             public.chat_list (view — نفس تعريف patch_152 + حقول الحساب التجاري)
-- ROLLBACK:   patch_173_business_accounts_ROLLBACK.sql
-- ============================================================
-- الحساب التجاري (ك-٤ في مرجع التصميم): جدول `business_profiles` علاقة ١:١
-- مع `auth.users`، وبياناته في قايمة الأعضاء، وكارت في أول المحادثة.
--
-- المشكلة: مفيش أي مفهوم «حساب تجاري» في الريبو. والكارت في واتساب بيقعد
-- **جوه** المحادثة في أولها، مش درج جانبي.
--
-- اللي بيعمله الباتش:
--   ١) جدول `business_profiles` (user_id مفتاح أساسي) مع RLS: القراءة
--      للجميع (الكارت بيانات عامة)، والكتابة لصاحب الحساب بس.
--   ٢) `is_verified` محمي بتريجر: أي تغيير ليه من غير `service_role`
--      بيرمي استثناء. الشارة دي إدارية، مش بيعدّلها العميل.
--   ٣) `chat_list` بنفس تعريف patch_152 بالحرف + أربع حقول للحساب التجاري
--      في json_build_object بتاع الأعضاء (join واحد زيادة).
--
-- توافق: لو الباتش ما اتطبّقش، `is_business` بترجع false في الكلاينت
-- (map['is_business'] == true) فالكارت ما بيظهرش — مفيش كراش.
--
-- آمن يتشغّل أكتر من مرة.
-- ============================================================
begin;

-- ------------------------------------------------------------
-- ١) الجدول
-- ------------------------------------------------------------
create table if not exists public.business_profiles (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  business_name text not null default '',
  category      text not null default '',
  description   text not null default '',
  hours         jsonb not null default '{}'::jsonb,
  address       text not null default '',
  website       text not null default '',
  -- الرقم العام للنشاط (E.164). مش إجباري: مش كل نشاط عنده رقم، والكارت
  -- بيعرض زرار «إضافة إلى جهات الاتصال» بس لو موجود.
  phone         text,
  is_verified   boolean not null default false,
  updated_at    timestamptz not null default now()
);

comment on table public.business_profiles is
  'بيانات الحساب التجاري. صف واحد لكل حساب، والقراءة عامة والكتابة لصاحبه.';
comment on column public.business_profiles.is_verified is
  'شارة التوثيق. إدارية: التريجر بيرفض أي تغيير من غير service_role.';

do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.business_profiles'::regclass
       and conname = 'business_profiles_name_len'
  ) then
    alter table public.business_profiles
      add constraint business_profiles_name_len
      check (char_length(btrim(business_name)) <= 60);
  end if;
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.business_profiles'::regclass
       and conname = 'business_profiles_phone_format'
  ) then
    alter table public.business_profiles
      add constraint business_profiles_phone_format
      check (phone is null or phone ~ '^\+[1-9][0-9]{7,14}$');
  end if;
end;
$$;

alter table public.business_profiles enable row level security;

drop policy if exists business_profiles_public_read on public.business_profiles;
create policy business_profiles_public_read on public.business_profiles
  for select using (true);

drop policy if exists business_profiles_owner_insert on public.business_profiles;
create policy business_profiles_owner_insert on public.business_profiles
  for insert with check (auth.uid() = user_id and is_verified = false);

drop policy if exists business_profiles_owner_update on public.business_profiles;
create policy business_profiles_owner_update on public.business_profiles
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists business_profiles_owner_delete on public.business_profiles;
create policy business_profiles_owner_delete on public.business_profiles
  for delete using (auth.uid() = user_id);

-- ------------------------------------------------------------
-- ٢) حماية شارة التوثيق
--
-- search_path فاضي: الدالة مش بتنادي غير `auth.role()` و`current_setting`
-- (الاتنين مؤهّلين/من pg_catalog)، فمفيش أي اسم بيتحل من مسار المستخدم.
-- ------------------------------------------------------------
create or replace function public.fn_protect_business_verified()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_verified is distinct from old.is_verified
     and coalesce(current_setting('role', true), '') <> 'service_role'
     and auth.role() is distinct from 'service_role' then
    raise exception 'الشارة إدارية — مش من العميل';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

revoke execute on function public.fn_protect_business_verified() from public;
revoke execute on function public.fn_protect_business_verified() from anon;
revoke execute on function public.fn_protect_business_verified() from authenticated;

drop trigger if exists trg_protect_business_verified on public.business_profiles;
create trigger trg_protect_business_verified
  before update on public.business_profiles
  for each row execute function public.fn_protect_business_verified();

-- ------------------------------------------------------------
-- ٣) الصلاحيات: قراءة للجميع، وكتابة لصاحب الحساب (الـ RLS بيفلتر)
-- ------------------------------------------------------------
grant select on public.business_profiles to authenticated;
grant insert, update, delete on public.business_profiles to authenticated;

-- ------------------------------------------------------------
-- ٤) chat_list: نفس تعريف patch_152 + حقول الحساب التجاري في الأعضاء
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
  on m.chat_id = c.id and m.user_id = (select auth.uid());

commit;

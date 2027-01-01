-- ============================================================
-- patch_011_contacts.sql
--
-- مطابقة دفتر التليفونات: التطبيق يعرف مين من أصحابه عنده حساب،
-- من غير ما دفتر التليفونات كله يطلع من الموبايل.
--
-- الفكرة: الموبايل بيحوّل كل رقم لـ SHA-256 وبيبعت البصمات بس.
-- السيرفر عنده بصمة رقم كل مستخدم، فبيقارن بصمة ببصمة. الرقم نفسه
-- مش بيتبعت ولا بيتخزن في أي مكان.
--
-- إضافي: عمود واحد جديد على profiles + تلات دوال. مفيش صف بيتلمس.
--
-- ملاحظة أمنية لازم تتقال بصراحة:
-- أي مستخدم مسموح له يقدر يسأل "الرقم ده متسجل عندكم؟" عن طريق بصمته.
-- يعني ده أوراكل تعديد أرقام، محدود بحجم التطبيق ده (ناس معزومين بكود)
-- ومحدود بـ 500 بصمة في الطلب. لو التطبيق كبر، الحل الصح rate limit
-- على مستوى الـ gateway، مش في SQL.
-- ============================================================


-- ------------------------------------------------------------
-- 1) بصمة الرقم على البروفايل
--
-- 64 حرف hex = SHA-256. القيد بيمنع أي شكل تاني يتخزن بالغلط.
-- ------------------------------------------------------------
alter table public.profiles
  add column if not exists phone_hash text;

alter table public.profiles
  drop constraint if exists profiles_phone_hash_format;
alter table public.profiles
  add constraint profiles_phone_hash_format
  check (phone_hash is null or phone_hash ~ '^[0-9a-f]{64}$');

-- رقم واحد = حساب واحد. مفيش اتنين بنفس البصمة.
create unique index if not exists profiles_phone_hash_uniq
  on public.profiles (phone_hash)
  where phone_hash is not null;

comment on column public.profiles.phone_hash is
  'SHA-256 للرقم بصيغة E.164. الرقم نفسه مش متخزن.';


-- ------------------------------------------------------------
-- 2) المستخدم بيحط بصمة رقمه — لنفسه بس
-- ------------------------------------------------------------
create or replace function public.set_my_phone_hash(p_hash text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_hash text := lower(trim(coalesce(p_hash, '')));
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;
  if v_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'صيغة البصمة غلط';
  end if;

  -- لو البصمة دي متاخدة لحساب تاني، بنرفض بدل ما نعمل تصادم غامض
  if exists (
    select 1 from public.profiles
     where phone_hash = v_hash and id <> v_me
  ) then
    raise exception 'الرقم ده متسجل على حساب تاني';
  end if;

  update public.profiles set phone_hash = v_hash where id = v_me;
end;
$$;

revoke execute on function public.set_my_phone_hash(text) from public, anon;
grant  execute on function public.set_my_phone_hash(text) to authenticated;


-- ------------------------------------------------------------
-- 3) شيل بصمة رقمي
-- ------------------------------------------------------------
create or replace function public.clear_my_phone_hash()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  update public.profiles set phone_hash = null where id = v_me;
end;
$$;

revoke execute on function public.clear_my_phone_hash() from public, anon;
grant  execute on function public.clear_my_phone_hash() to authenticated;


-- ------------------------------------------------------------
-- 4) المطابقة: بتبعت بصمات، بترجع اللي عندهم حساب بس
--
-- security definer عشان تقرا بروفايلات مش منشورة للكل، بس بترجع
-- الأعمدة دي بس: الهوية، الاسم، اسم المستخدم، والبصمة اللي طابقت.
-- مفيش إيميل ولا رقم ولا أي حاجة تانية بتطلع.
-- ------------------------------------------------------------
create or replace function public.match_contacts(p_hashes text[])
returns table (
  user_id      uuid,
  username     text,
  display_name text,
  phone_hash   text
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
  v_list text[];
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;

  -- تنضيف وتقصير: شكل صحيح بس، وبحد أقصى 500 بصمة في الطلب
  select array_agg(distinct h) into v_list
    from (
      select lower(trim(x)) as h
        from unnest(coalesce(p_hashes, array[]::text[])) as x
       where lower(trim(x)) ~ '^[0-9a-f]{64}$'
       limit 500
    ) s;

  if v_list is null or array_length(v_list, 1) is null then
    return;
  end if;

  return query
    select p.id, p.username, p.display_name, p.phone_hash
      from public.profiles p
     where p.phone_hash = any (v_list)
       and p.id <> v_me
       and p.onboarded = true;
end;
$$;

revoke execute on function public.match_contacts(text[]) from public, anon;
grant  execute on function public.match_contacts(text[]) to authenticated;


-- ============================================================
-- للتأكد بعد التطبيق:
--   select column_name, data_type from information_schema.columns
--    where table_name = 'profiles' and column_name = 'phone_hash';
--
--   -- بعد ما تحط بصمة رقمك من التطبيق، البصمة بتيجي من العميل
--   -- (Dart بيحسبها) — السيرفر مش محتاج pgcrypto خالص:
--   select username, phone_hash from public.profiles where phone_hash is not null;
--   -- والمطابقة بترجع اللي عندهم حساب بس:
--   select * from public.match_contacts(array[(select phone_hash from public.profiles
--                                              where id <> auth.uid() and phone_hash is not null limit 1)]);
-- ============================================================

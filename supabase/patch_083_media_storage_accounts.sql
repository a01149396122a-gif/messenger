-- patch_083_media_storage_accounts.sql
-- توزيع ميديا التطبيق على أكتر من حساب Backblaze B2 (٣ حسابات × ١٠ جيجا مجانًا).
--
-- الفكرة: المسار (chat/… · status/… · avatar/…) هو هوية المرفق وبيعمل زي ما هو.
-- اللي بيتغير إن كل مسار بيتحجز على حساب واحد، والحجز ده متسجل هنا، فالقراءة
-- والحذف بيعرفوا الحساب من غير ما يشوفوا العميل أي حاجة جديدة.
--
-- المسارات القديمة (اللي اترفعت قبل الترحيل) مالهاش صف هنا، وبتتعامل كأنها على
-- الحساب الأول — وده صح لأن كل الميديا الحالية على الحساب الأول.
--
-- الصلاحيات: الجداول والدوال دي للسيرفر بس (service_role). مفيش سياسة RLS،
-- ومفيش grant لـ anon/authenticated، فمفيش عميل يقدر يقراها أو يعدّلها.

begin;

-- ===== الحسابات =====
create table if not exists public.media_storage_accounts (
  slot        smallint primary key,
  label       text not null default '',
  used_bytes  bigint not null default 0,
  disabled    boolean not null default false,
  updated_at  timestamptz not null default now()
);

insert into public.media_storage_accounts (slot, label)
values (1, 'b2-account-1'), (2, 'b2-account-2'), (3, 'b2-account-3')
on conflict (slot) do nothing;

-- ===== مين على أنهي حساب =====
create table if not exists public.media_storage_objects (
  path        text primary key,
  slot        smallint not null references public.media_storage_accounts (slot),
  bytes       bigint not null default 0,
  created_at  timestamptz not null default now()
);

create index if not exists media_storage_objects_slot_idx
  on public.media_storage_objects (slot);

alter table public.media_storage_accounts enable row level security;
alter table public.media_storage_objects  enable row level security;
revoke all on public.media_storage_accounts from public, anon, authenticated;
revoke all on public.media_storage_objects  from public, anon, authenticated;

-- ===== قياس الاستهلاك (دالة التنضيف بتكتب فيه) =====
create table if not exists public.b2_usage (
  id                bigserial primary key,
  bytes             bigint not null default 0,
  objects           integer not null default 0,
  cap_bytes         bigint not null default 0,
  percent           numeric(6, 2) not null default 0,
  alert             boolean not null default false,
  cap_reached       boolean not null default false,
  oversize_deleted  integer not null default 0,
  created_at        timestamptz not null default now()
);

alter table public.b2_usage add column if not exists slot smallint not null default 1;
-- القياس بقى على كل النسخ المخزّنة (اللي B2 بيحاسب عليها) مش على الأوبجكت
-- الحالي بس، فالسطر بقى فيه الرقمين.
alter table public.b2_usage enable row level security;
alter table public.b2_usage add column if not exists versions integer not null default 0;
alter table public.b2_usage add column if not exists versions_bytes bigint not null default 0;
revoke all on public.b2_usage from public, anon, authenticated;

-- ===== اختيار حساب لرفع جديد =====
-- بيرجّع رقم الحساب اللي اتحجز، أو null لو كل الحسابات وصلت السقف.
-- p_slots = الحسابات المضبوطة فعلاً في الأسرار. حساب لسه مااتعملش مابيدخلش
-- الاختيار، عشان الرفع مايقعش على حساب مالوش مفاتيح.
-- الحجز بيتم قبل الرفع: الحجم المعلن بيتحسب على الحساب، فمفيش حساب بيتعدّى
-- السقف بهدوء. الرفع اللي بيفشل بعد كده بيتشال حجزه في media_release_slot.
create or replace function public.media_reserve_slot(
  p_path  text,
  p_bytes bigint,
  p_cap   bigint,
  p_slots smallint[] default null
)
returns smallint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_slot  smallint;
  v_bytes bigint := greatest(coalesce(p_bytes, 0), 0);
  v_cap   bigint := greatest(coalesce(p_cap, 0), 0);
begin
  if p_path is null or p_path = '' then
    return null;
  end if;

  -- نفس المسار اترفع قبل كده: فضّي حجزه القديم الأول عشان مايتحسبش مرتين.
  update public.media_storage_accounts a
     set used_bytes = greatest(a.used_bytes - o.bytes, 0),
         updated_at = now()
    from public.media_storage_objects o
   where o.path = p_path
     and o.slot = a.slot;

  delete from public.media_storage_objects where path = p_path;

  select a.slot
    into v_slot
    from public.media_storage_accounts a
   where not a.disabled
     and (p_slots is null or a.slot = any (p_slots))
     and (v_cap = 0 or a.used_bytes + v_bytes <= v_cap)
   order by a.used_bytes asc, a.slot asc
   limit 1;

  if v_slot is null then
    return null;
  end if;

  insert into public.media_storage_objects (path, slot, bytes)
  values (p_path, v_slot, v_bytes);

  update public.media_storage_accounts
     set used_bytes = used_bytes + v_bytes,
         updated_at = now()
   where slot = v_slot;

  return v_slot;
end;
$$;

-- ===== الحساب اللي عليه مسار معيّن =====
-- المسار اللي مالوش صف = ميديا قديمة على الحساب الأول.
create or replace function public.media_slot_for(p_path text)
returns smallint
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select o.slot from public.media_storage_objects o where o.path = p_path),
    1::smallint
  );
$$;

-- نفس الحاجة لمجموعة مسارات في نداء واحد (التنضيف بيمسح بالجملة).
create or replace function public.media_slots_for(p_paths text[])
returns table (path text, slot smallint)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select t.p as path, coalesce(o.slot, 1::smallint) as slot
    from unnest(coalesce(p_paths, array[]::text[])) as t(p)
    left join public.media_storage_objects o on o.path = t.p;
$$;

-- ===== تحرير الحجز بعد الحذف =====
create or replace function public.media_release_slot(p_path text)
returns smallint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_slot  smallint;
  v_bytes bigint;
begin
  delete from public.media_storage_objects
   where path = p_path
  returning slot, bytes into v_slot, v_bytes;

  if v_slot is null then
    return null;
  end if;

  update public.media_storage_accounts
     set used_bytes = greatest(used_bytes - coalesce(v_bytes, 0), 0),
         updated_at = now()
   where slot = v_slot;

  return v_slot;
end;
$$;

create or replace function public.media_release_slots(p_paths text[])
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer;
begin
  with gone as (
    delete from public.media_storage_objects
     where path = any (coalesce(p_paths, array[]::text[]))
    returning slot, bytes
  ), per_slot as (
    select slot, sum(bytes) as bytes, count(*) as n from gone group by slot
  ), upd as (
    update public.media_storage_accounts a
       set used_bytes = greatest(a.used_bytes - coalesce(per_slot.bytes, 0), 0),
           updated_at = now()
      from per_slot
     where a.slot = per_slot.slot
    returning per_slot.n
  )
  select coalesce(sum(n), 0) into v_count from upd;

  return coalesce(v_count, 0);
end;
$$;

-- ===== تصحيح العدّاد من قياس حقيقي =====
-- التنضيف بيقيس حجم البكت الحقيقي من B2؛ الرقم ده هو اللي بيحكم على الحساب
-- إنه قرب يمتنع. الحجز اليومي بيفضل تقديري، والقياس بيصحّحه.
create or replace function public.media_set_usage(p_slot smallint, p_bytes bigint)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  update public.media_storage_accounts
     set used_bytes = greatest(coalesce(p_bytes, 0), 0),
         updated_at = now()
   where slot = p_slot;
$$;

-- ===== الصلاحيات: السيرفر بس =====
revoke all on function public.media_reserve_slot(text, bigint, bigint, smallint[]) from public, anon, authenticated;
revoke all on function public.media_slot_for(text) from public, anon, authenticated;
revoke all on function public.media_slots_for(text[]) from public, anon, authenticated;
revoke all on function public.media_release_slot(text) from public, anon, authenticated;
revoke all on function public.media_release_slots(text[]) from public, anon, authenticated;
revoke all on function public.media_set_usage(smallint, bigint) from public, anon, authenticated;

grant execute on function public.media_reserve_slot(text, bigint, bigint, smallint[]) to service_role;
grant execute on function public.media_slot_for(text) to service_role;
grant execute on function public.media_slots_for(text[]) to service_role;
grant execute on function public.media_release_slot(text) to service_role;
grant execute on function public.media_release_slots(text[]) to service_role;
grant execute on function public.media_set_usage(smallint, bigint) to service_role;

commit;

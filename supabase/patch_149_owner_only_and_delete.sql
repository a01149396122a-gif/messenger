-- ============================================================
--  patch_149 — الحظر للمالك بس + مسح رسالة مخالفة + منع رقم محظور
-- ============================================================
-- ١. `admin_set_user_state` و`admin_clear_user_sessions`: الحارس بقى
--    `is_app_owner()` بدل `is_app_staff()` — المشرف بيشوف، المالك بيعمل.
--    (`admin_remote_config_set` مالك من الأول في patch_141 — متأكد هنا
--     بالتعليق والتحقق، مش بإعادة تعريف.)
-- ٢. `admin_delete_message`: حذف **ناعم** لرسالة مخالفة (deleted_at /
--    deleted_by / deleted_reason) بحارس مالك + سطر في `admin_access_log`.
--    مفيش حذف نهائي، ومفيش لمس للـstorage — الملف بيفضل مكانه، الشاشة
--    بس بتظهر «اتمسحت للمخالفة».
-- ٣. `blocked_phones`: أرقام ممنوعة من إنشاء حساب + تريجر على
--    `auth.users` بيرفض التسجيل بالرقم المحظور برسالة عربية.
--
-- متطلبات: patch_128 (is_app_owner) وpatch_141 (admin_access_log مش هنا —
-- السجل من patch_146) وpatch_146.
-- آمن يتشغّل أكتر من مرة.
-- الرجوع: patch_149_owner_only_and_delete_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) الحظر ومسح الجلسات: للمالك بس
-- ------------------------------------------------------------
create or replace function public.admin_set_user_state(
  p_user   uuid,
  p_state  text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if not public.is_app_owner() then
    raise exception 'الحظر للمالك بس';
  end if;
  if p_state not in ('active', 'suspended', 'banned') then
    raise exception 'حالة غير معروفة: %', p_state;
  end if;
  if p_user is null then
    raise exception 'مستخدم غير معروف';
  end if;
  if p_user = auth.uid() then
    raise exception 'مش ممكن تغيّر حالة حسابك';
  end if;
  if exists (
    select 1 from public.app_admins a
     where a.user_id = p_user and a.role = 'owner'
  ) then
    raise exception 'مش ممكن تغيّر حالة المالك';
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_user) then
    raise exception 'المستخدم مش موجود';
  end if;
  if v_reason is not null and char_length(v_reason) > 200 then
    raise exception 'السبب طويل — ٢٠٠ حرف كحد أقصى';
  end if;

  update public.profiles p
     set banned_at = case when p_state = 'banned' then now() else null end,
         banned_by = case when p_state = 'banned' then auth.uid() else null end,
         banned_reason = case when p_state = 'banned' then v_reason else null end,
         suspended_at = case when p_state = 'suspended' then now() else null end,
         suspended_by = case when p_state = 'suspended' then auth.uid() else null end,
         suspended_reason = case when p_state = 'suspended' then v_reason else null end
   where p.id = p_user;

  if p_state <> 'active' then
    perform public.admin_clear_user_sessions(p_user);
  end if;
end;
$$;

comment on function public.admin_set_user_state(uuid, text, text) is
  'حظر/تعليق/إرجاع حساب — للمالك بس (patch_149). بيطرد الجلسات في نفس المعاملة.';

revoke all on function public.admin_set_user_state(uuid, text, text) from public, anon;
grant execute on function public.admin_set_user_state(uuid, text, text) to authenticated;

create or replace function public.admin_clear_user_sessions(p_user uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer := 0;
begin
  if not public.is_app_owner() then
    raise exception 'مسح الجلسات للمالك بس';
  end if;
  if p_user is null then
    raise exception 'مستخدم غير معروف';
  end if;

  delete from auth.sessions s where s.user_id = p_user;
  get diagnostics v_count = row_count;

  if to_regclass('auth.refresh_tokens') is not null then
    execute 'delete from auth.refresh_tokens where user_id = $1' using p_user;
  end if;

  delete from public.device_tokens d where d.user_id = p_user;

  return v_count;
end;
$$;

comment on function public.admin_clear_user_sessions(uuid) is
  'مسح جلسات مستخدم (كل الأجهزة) — للمالك بس (patch_149).';

revoke all on function public.admin_clear_user_sessions(uuid) from public, anon;
grant execute on function public.admin_clear_user_sessions(uuid) to authenticated;

-- `admin_remote_config_set` مالك من patch_141 (حارس is_app_owner جوه
-- الدالة، وسياسة «only owner updates remote config» في patch_128).
-- مفيش إعادة تعريف هنا — التحقق:
--   select pg_get_functiondef('public.admin_remote_config_set(jsonb)'::regprocedure)
--     like '%is_app_owner%';                      -- true

-- ------------------------------------------------------------
-- ٢) مسح رسالة مخالفة (حذف ناعم)
-- ------------------------------------------------------------
alter table public.messages
  add column if not exists deleted_by     uuid references auth.users (id) on delete set null,
  add column if not exists deleted_reason text;

comment on column public.messages.deleted_by is
  'مين مسح الرسالة (إداريًا أو صاحبها). الحذف ناعم: الصف بيفضل والـstorage مابيتلمسش.';
comment on column public.messages.deleted_reason is
  'سبب الحذف الإداري — بيتعرض في العارض وسجل الوصول.';

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'messages_deleted_reason_len'
  ) then
    alter table public.messages
      add constraint messages_deleted_reason_len
      check (deleted_reason is null
             or char_length(deleted_reason) between 1 and 200);
  end if;
end $$;

create or replace function public.admin_delete_message(
  p_message_id uuid,
  p_reason     text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_chat   uuid;
begin
  if not public.is_app_owner() then
    raise exception 'مسح الرسايل للمالك بس';
  end if;
  if p_message_id is null then
    raise exception 'رسالة غير معروفة';
  end if;
  if v_reason is not null and char_length(v_reason) > 200 then
    raise exception 'السبب طويل — ٢٠٠ حرف كحد أقصى';
  end if;

  update public.messages m
     set deleted_at = coalesce(m.deleted_at, now()),
         deleted_by = auth.uid(),
         deleted_reason = v_reason
   where m.id = p_message_id
  returning m.chat_id into v_chat;

  if v_chat is null then
    raise exception 'الرسالة مش موجودة';
  end if;

  insert into public.admin_access_log
    (staff_id, action, target_type, target_id, target_label, note)
  values (
    auth.uid(), 'message_delete', 'message', p_message_id,
    left(coalesce(v_reason, '(من غير سبب)'), 120),
    'حذف ناعم لرسالة مخالفة'
  );
end;
$$;

comment on function public.admin_delete_message(uuid, text) is
  'حذف ناعم لرسالة مخالفة (deleted_at/deleted_by/deleted_reason) — للمالك بس، ومسجّل.';

revoke all on function public.admin_delete_message(uuid, text) from public, anon;
grant execute on function public.admin_delete_message(uuid, text) to authenticated;

-- ------------------------------------------------------------
-- ٣) أرقام ممنوعة من التسجيل
-- ------------------------------------------------------------
create table if not exists public.blocked_phones (
  phone_e164 text primary key,
  reason     text,
  blocked_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

comment on table public.blocked_phones is
  'أرقام ممنوعة من إنشاء حساب جديد. الوصول من الدوال (definer) بس.';

alter table public.blocked_phones enable row level security;
revoke all on public.blocked_phones from public, anon, authenticated;

-- توحيد شكل الرقم: أرقام بس مع '+' في الأول.
create or replace function public.normalize_phone(p_phone text)
returns text
language sql
immutable
as $$
  select case
           when p_phone is null then null
           else '+' || regexp_replace(p_phone, '[^0-9]', '', 'g')
         end;
$$;

revoke all on function public.normalize_phone(text) from public, anon;
grant execute on function public.normalize_phone(text) to authenticated;

create or replace function public.admin_block_phone(
  p_phone  text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_phone  text := public.normalize_phone(p_phone);
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if not public.is_app_owner() then
    raise exception 'منع الأرقام للمالك بس';
  end if;
  if v_phone is null or char_length(v_phone) < 8 then
    raise exception 'رقم غير صالح';
  end if;

  insert into public.blocked_phones (phone_e164, reason, blocked_by)
  values (v_phone, v_reason, auth.uid())
  on conflict (phone_e164) do update
    set reason = coalesce(excluded.reason, public.blocked_phones.reason);

  insert into public.admin_access_log
    (staff_id, action, target_type, target_id, target_label, note)
  values (auth.uid(), 'phone_block', 'phone', null, v_phone,
          left(coalesce(v_reason, '(من غير سبب)'), 120));
end;
$$;

revoke all on function public.admin_block_phone(text, text) from public, anon;
grant execute on function public.admin_block_phone(text, text) to authenticated;

create or replace function public.admin_unblock_phone(p_phone text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_phone text := public.normalize_phone(p_phone);
begin
  if not public.is_app_owner() then
    raise exception 'منع الأرقام للمالك بس';
  end if;
  if v_phone is null then
    raise exception 'رقم غير صالح';
  end if;

  delete from public.blocked_phones b where b.phone_e164 = v_phone;

  insert into public.admin_access_log
    (staff_id, action, target_type, target_id, target_label, note)
  values (auth.uid(), 'phone_unblock', 'phone', null, v_phone, 'فك منع رقم');
end;
$$;

revoke all on function public.admin_unblock_phone(text) from public, anon;
grant execute on function public.admin_unblock_phone(text) to authenticated;

create or replace function public.admin_blocked_phones(p_limit integer default 100)
returns table (
  phone_e164 text,
  reason     text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 100), 1), 500);
begin
  if not public.is_app_owner() then
    raise exception 'قايمة الأرقام المحظورة للمالك بس';
  end if;

  return query
  select b.phone_e164, b.reason, b.created_at
    from public.blocked_phones b
   order by b.created_at desc
   limit v_limit;
end;
$$;

revoke all on function public.admin_blocked_phones(integer) from public, anon;
grant execute on function public.admin_blocked_phones(integer) to authenticated;

-- التريجر: التسجيل بالرقم المحظور بيترفض.
--
-- بيرجّع null في الحالات التانية زي ما هو (return new)، فمابيلمسش أي
-- تسجيل عادي: إيميل من غير رقم، أو رقم مش في القايمة.
create or replace function public.tg_block_signup_phone()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text;
begin
  v_phone := public.normalize_phone(new.phone);
  if v_phone is null then
    return new;
  end if;

  if exists (select 1 from public.blocked_phones b where b.phone_e164 = v_phone) then
    raise exception 'الرقم ده محظور من إنشاء حساب جديد على رسايل'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;

revoke all on function public.tg_block_signup_phone() from public, anon, authenticated;

drop trigger if exists block_signup_phone on auth.users;
create trigger block_signup_phone
  before insert on auth.users
  for each row execute function public.tg_block_signup_phone();

commit;

-- التحقق بعد التطبيق:
--   -- ١) المشرف مابيقدرش يحظر
--   select public.admin_set_user_state('<uuid>', 'banned');   -- ERROR: الحظر للمالك بس
--   -- ٢) المالك بيمسح رسالة
--   select public.admin_delete_message('<message-uuid>', 'محتوى مخالف');
--   select deleted_at, deleted_by, deleted_reason from public.messages where id = '<message-uuid>';
--   select action, target_label from public.admin_access_log order by created_at desc limit 3;
--   -- ٣) رقم محظور مايعملش حساب
--   select public.admin_block_phone('+201000000000', 'تحايل');
--   -- محاولة تسجيل بالرقم ده → ERROR: الرقم ده محظور من إنشاء حساب جديد على رسايل
--   -- تسجيل عادي (إيميل أو رقم تاني) → عادي

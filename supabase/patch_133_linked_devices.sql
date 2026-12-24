-- ============================================================
--  patch_133 — الأجهزة المرتبطة (v1)
--
--  اللي بيعمله:
--  1) عمود device_name على device_tokens (اسم الجهاز اللي المستخدم يشوفه).
--  2) register_device_token بتاخد الاسم كمان (النسخة القديمة بتتشال عشان
--     مايبقاش فيه overload بيفضّل الـ٤ باراميتر ويضيّع الاسم).
--  3) list_my_devices(): صفوف المستخدم الحالي بس.
--  4) revoke_device(p_device_id): مسح صف جهاز = وقف إشعاراته فورًا.
--     (مش إبطال جلسة — ده v2، شوف LINKED_DEVICES_V2.md)
--
--  الرجوع: patch_133_linked_devices_ROLLBACK.sql
-- ============================================================

alter table public.device_tokens
  add column if not exists device_name text;

-- ===== التسجيل: نفس الدالة + اسم الجهاز =====
drop function if exists public.register_device_token(text, text, boolean, text);
drop function if exists public.register_device_token(text, text, boolean);
drop function if exists public.register_device_token(text, text);

create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android',
  p_supports_inline_reply boolean default false,
  p_device_id text default null,
  p_device_name text default null
)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_me     uuid := (select auth.uid());
  v_token  text := trim(coalesce(p_token, ''));
  v_device text := nullif(trim(coalesce(p_device_id, '')), '');
  v_name   text := nullif(trim(coalesce(p_device_name, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if length(v_token) < 20 then raise exception 'token غير صالح'; end if;
  if v_device is not null and (length(v_device) < 8 or length(v_device) > 128) then
    raise exception 'device id غير صالح';
  end if;
  if v_name is not null and length(v_name) > 64 then
    v_name := left(v_name, 64);
  end if;

  -- التوكن الواحد مابيتبعش أكتر من حساب
  delete from public.device_tokens
   where token = v_token and user_id <> v_me;

  -- نفس الجهاز بتوكن جديد: الصف القديم بيتشال بدل ما يتراكم
  if v_device is not null then
    delete from public.device_tokens
     where user_id = v_me and device_id = v_device and token <> v_token;
  end if;

  insert into public.device_tokens
         (user_id, token, platform, supports_inline_reply, device_id,
          device_name, updated_at)
  values (v_me, v_token, coalesce(nullif(trim(p_platform), ''), 'android'),
          coalesce(p_supports_inline_reply, false), v_device, v_name, now())
  on conflict (user_id, token) do update
    set platform              = excluded.platform,
        supports_inline_reply = excluded.supports_inline_reply,
        device_id             = coalesce(excluded.device_id, public.device_tokens.device_id),
        device_name           = coalesce(excluded.device_name, public.device_tokens.device_name),
        updated_at            = now();

  -- سقف احتياطي: أحدث ١٠ صفوف لكل مستخدم
  delete from public.device_tokens
   where user_id = v_me
     and token in (
       select token from public.device_tokens
        where user_id = v_me
        order by updated_at desc
        offset 10
     );
end;
$$;

revoke all on function public.register_device_token(text, text, boolean, text, text) from public;
grant execute on function public.register_device_token(text, text, boolean, text, text) to authenticated;

-- ===== القراءة: أجهزة المستخدم الحالي =====
create or replace function public.list_my_devices()
returns table (
  device_id      text,
  device_name    text,
  platform       text,
  created_at     timestamptz,
  last_active_at timestamptz
)
language sql
security definer
set search_path to 'public', 'pg_temp'
as $$
  select d.device_id, d.device_name, d.platform, d.created_at, d.updated_at
    from public.device_tokens d
   where d.user_id = (select auth.uid())
     and d.device_id is not null
   order by d.updated_at desc;
$$;

revoke all on function public.list_my_devices() from public, anon;
grant execute on function public.list_my_devices() to authenticated;

-- ===== الإبطال: مسح صف جهاز = وقف إشعاراته =====
create or replace function public.revoke_device(p_device_id text)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_me     uuid := (select auth.uid());
  v_device text := nullif(trim(coalesce(p_device_id, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if v_device is null then raise exception 'device id غير صالح'; end if;

  delete from public.device_tokens
   where user_id = v_me and device_id = v_device;
end;
$$;

revoke all on function public.revoke_device(text) from public, anon;
grant execute on function public.revoke_device(text) to authenticated;

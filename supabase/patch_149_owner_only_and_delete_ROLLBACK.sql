-- ============================================================
--  patch_149_owner_only_and_delete_ROLLBACK.sql
--  رجوع patch_149.
--
--  بيرجّع الحارسين لـ`is_app_staff()` (زي patch_141) وبيشيل مسح الرسالة
--  وقايمة الأرقام المحظورة والتريجر.
--
--  ملاحظة: الأعمدة deleted_by/deleted_reason بتتمسح، يعني سبب الحذف
--  الإداري بيضيع (الرسالة نفسها بتفضل محذوفة لو deleted_at كان متحدد).
-- ============================================================

begin;

-- ١) التريجر والقايمة
drop trigger if exists block_signup_phone on auth.users;
drop function if exists public.tg_block_signup_phone();
drop function if exists public.admin_blocked_phones(integer);
drop function if exists public.admin_unblock_phone(text);
drop function if exists public.admin_block_phone(text, text);
drop function if exists public.normalize_phone(text);
drop table if exists public.blocked_phones;

-- ٢) مسح الرسالة
drop function if exists public.admin_delete_message(uuid, text);
alter table public.messages drop constraint if exists messages_deleted_reason_len;
alter table public.messages
  drop column if exists deleted_by,
  drop column if exists deleted_reason;

-- ٣) الحارسين يرجعوا staff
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
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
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

create or replace function public.admin_clear_user_sessions(p_user uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer := 0;
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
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

commit;

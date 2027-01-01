-- ============================================================
--  patch_141_admin_console_ROLLBACK.sql
--  رجوع لوحة تحكم المالك v1 (patch_141).
--
--  اللي بيترجع:
--   ١. سياسة `messages_active_account` (الإرسال المحظور).
--   ٢. الدوال: account_can_send / my_account_state / admin_*.
--   ٣. أعمدة الحالة على `profiles` + فهارسها + قيد طول السبب.
--
--  اللي مش بيترجع: الجلسات الممسوحة وحالات الحظر اللي اتكتبت. الرجوع
--  بيرجّع الشكل مش التاريخ — الحظر بيتشال من الأعمدة اللي بتتمسح هنا،
--  فكل الحسابات بترجع نشطة بعد الرجوع.
--
--  آمن يتشغّل أكتر من مرة: كل حاجة if exists.
-- ============================================================

begin;

-- ١) الحارس على الإرسال
drop policy if exists messages_active_account on public.messages;

-- ٢) الدوال
drop function if exists public.admin_remote_config_set(jsonb);
drop function if exists public.admin_remote_config_get();
drop function if exists public.admin_stats();
drop function if exists public.admin_set_user_state(uuid, text, text);
drop function if exists public.admin_user_detail(uuid);
drop function if exists public.admin_users_search(text, integer);
drop function if exists public.admin_clear_user_sessions(uuid);
drop function if exists public.my_account_state();
drop function if exists public.account_can_send();

-- ٣) الأعمدة والفهارس والقيد
alter table public.profiles
  drop constraint if exists profiles_state_reason_len;

drop index if exists public.profiles_banned_idx;
drop index if exists public.profiles_suspended_idx;
drop index if exists public.profiles_username_lower_idx;
drop index if exists public.profiles_created_idx;

alter table public.profiles
  drop column if exists banned_at,
  drop column if exists banned_by,
  drop column if exists banned_reason,
  drop column if exists suspended_at,
  drop column if exists suspended_by,
  drop column if exists suspended_reason;

commit;

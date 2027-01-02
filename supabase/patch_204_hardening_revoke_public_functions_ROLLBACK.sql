-- ============================================================
-- patch_204_hardening_revoke_public_functions_ROLLBACK.sql
-- يرجّع الصلاحية الافتراضية (PUBLIC EXECUTE) للأربع دوال.
--
-- ⚠️ ده رجوع لصلاحية أوسع مش لعيب — استخدمه بس لو السحب كسر مسار حقيقي.
-- ============================================================

begin;

grant execute on function public.ar_norm(text) to public;
grant execute on function public.ar_norm_digits(text) to public;
grant execute on function public.tg_call_session_touch() to public;
grant execute on function public.app_remote_config_guard_secrets() to public;

commit;

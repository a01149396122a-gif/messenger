-- patch_212_revoke_cleanup_statuses.sql
--
-- `cleanup_expired_statuses()` اتنفّذت على القاعدة الحيّة بصلاحية
-- `authenticated`/`anon` مسحوبة، لكن السحب ده مش في الريبو — فأي sync جاي
-- من الريبو بيرجّع الصلاحية.
--
-- الدالة بتنضّف حالات منتهية؛ مفيش سبب يخلي أي مستخدم مسجّل يناديها.
-- رجوع: patch_212_revoke_cleanup_statuses_ROLLBACK.sql

begin;

revoke execute on function public.cleanup_expired_statuses() from public, anon, authenticated;
grant  execute on function public.cleanup_expired_statuses() to service_role;

commit;

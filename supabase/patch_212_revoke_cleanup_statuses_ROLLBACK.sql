-- patch_212_revoke_cleanup_statuses_ROLLBACK.sql
begin;
grant execute on function public.cleanup_expired_statuses() to authenticated;
commit;

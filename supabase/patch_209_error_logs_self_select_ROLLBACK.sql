-- patch_209_error_logs_self_select_ROLLBACK.sql
begin;
drop policy if exists client_error_logs_self_read on public.client_error_logs;
commit;

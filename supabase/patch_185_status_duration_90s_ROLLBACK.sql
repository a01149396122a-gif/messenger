-- ============================================================
-- patch_185_status_duration_90s_ROLLBACK.sql
-- يرجّع الحالة اللي كانت قبل patch_185_status_duration_90s.sql
-- (القيد statuses_duration_check على 0..60000 زي patch_037)
--
-- تحذير: قبل التنفيذ لازم تتأكد إن مفيش حالة محفوظة بمدة أكبر من ٦٠٬٠٠٠ms،
-- وإلا `add constraint` هيفشل:
--   select count(*) from public.statuses where duration_ms > 60000;
-- ============================================================

begin;

alter table public.statuses drop constraint if exists statuses_duration_check;
alter table public.statuses add constraint statuses_duration_check
  check (duration_ms is null or duration_ms between 0 and 60000);

commit;

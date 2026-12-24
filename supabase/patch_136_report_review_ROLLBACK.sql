-- رجوع patch_136 — مراجعة البلاغات
begin;

drop function if exists public.admin_set_report_status(uuid, text);
drop function if exists public.admin_reports_feed(text, text, integer);

drop policy if exists content_reports_staff_read on public.content_reports;
drop policy if exists content_reports_staff_update on public.content_reports;

revoke select, update on public.content_reports from authenticated;

alter table public.content_reports
  drop constraint if exists content_reports_status_check,
  drop column if exists reviewed_at,
  drop column if exists reviewed_by,
  drop column if exists status;

drop index if exists public.content_reports_status_idx;

commit;

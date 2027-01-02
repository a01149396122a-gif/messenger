-- patch_209_error_logs_self_select.sql
--
-- سياسة SELECT إضافية على `client_error_logs`: المستخدم يقرا صفوفه هو.
--
-- **مش السبب في إن الجدول كان ميّت** — الكلاينت مبعتش `.select()` بعد
-- `.insert(` في أي مكان (اتأكد بالسيرش على الكود). السبب كان
-- `ClientLogPolicy.shouldUpload` بتمنع الكتابة في release (اتصلح في
-- `lib/data/client_log_policy.dart`). الباتش ده بيمنع فشل صامت لو أي كود
-- جديد استخدم `INSERT ... RETURNING` — `RETURNING` محتاج SELECT كمان،
-- وسياسة SELECT الحالية `is_app_staff()` بس، فبيرمي 42501 ويرجّع الـINSERT.
--
-- إضافة مش استبدال: سياسة الموظفين بتفضل زي ما هي.
-- رجوع: patch_209_error_logs_self_select_ROLLBACK.sql

begin;

drop policy if exists client_error_logs_self_read on public.client_error_logs;
create policy client_error_logs_self_read on public.client_error_logs
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or user_id is null
  );

commit;

-- patch_102_statuses_realtime.sql
-- الحالات على قناة realtime.
--
-- الشريط في التطبيق كان بيقرا الحالات عند الفتح وبعدين وقت
-- pull-to-refresh أو الرجوع من العارض. يعني لو حد نزّل حالة والتطبيق مفتوح،
-- مفيش حاجة بتقول للشريط يقرا تاني — الحالة الجديدة تفضل مش ظاهرة.
--
-- الاشتراك في العميل على `public.statuses` (insert/update/delete). Supabase
-- realtime بيحترم RLS: المشترك بيوصل له الحدث بس لو الصف مسموح له يقراه،
-- فمفيش حالة حد تاني بتتسرب. الجدول لازم يكون في منشور
-- `supabase_realtime` عشان الأحداث تتبعت أصلًا.
--
-- آمن لإعادة التطبيق.

begin;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'statuses'
     )
  then
    alter publication supabase_realtime add table public.statuses;
  end if;
end $$;

commit;

-- التحقق بعد التطبيق:
--   select * from pg_publication_tables
--    where pubname = 'supabase_realtime' and tablename = 'statuses';  -- صف واحد
--   -- من التطبيق: افتح الشريط، ونزّل حالة من حساب تاني → الشريط يتحدّث
--   -- لوحده في أقل من ثانية من غير pull-to-refresh.

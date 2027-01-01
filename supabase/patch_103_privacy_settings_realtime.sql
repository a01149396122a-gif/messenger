-- patch_103_privacy_settings_realtime.sql
-- صفوف `privacy_settings` على قناة realtime.
--
-- الهدف: لما صاحب الحالة يغيّر خصوصية حالته (everyone/contacts/nobody)،
-- الشريط عند الناس التانية يعيد القراءة فورًا بدل ما يفضل شايع الحالات
-- اللي اتقرت قبل التغيير (الصفوف نفسها RLS بتخفيها على السيرفر، بس
-- العميل بيعرض اللي حمّله قبل كده).
--
-- مهم: الجدول ده RLS بتاعه «صاحب الصف بس» (patch_060)، فحدث realtime بيوصل
-- لصاحب الصف على أجهزته التانية بس. الإشارة للناس التانية بتبعت كـbroadcast
-- من جهاز صاحب الحالة بعد الحفظ (`status-privacy-signal` في العميل)، ومفيش
-- فيها أي بيانات غير معرّف المُرسل.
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
          and tablename = 'privacy_settings'
     )
  then
    alter publication supabase_realtime add table public.privacy_settings;
  end if;
end $$;

commit;

-- التحقق بعد التطبيق:
--   select * from pg_publication_tables
--    where pubname = 'supabase_realtime' and tablename = 'privacy_settings';
--   -- من التطبيق: غيّر خصوصية الحالة على جهاز، وشوف الشريط على جهاز تاني
--   -- لنفس الحساب بيتحدّث من غير إعادة تشغيل.

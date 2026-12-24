-- ============================================================
-- patch_137 — صلاحية الحفظ لمدة الرسائل المختفية الافتراضية
-- ============================================================
-- العيب: patch_132 زوّد العمود `privacy_settings.default_disappearing_seconds`،
-- لكن صلاحيات `privacy_settings` على مستوى العمود (من patch_060:
-- last_seen, profile_photo, about, status, read_receipts, media_auto_download)
-- ما اتوسّعتش. في Postgres، العمود الجديد مش بيورث صلاحية UPDATE من الجدول،
-- فطلب الحفظ من التطبيق بيرجع permission denied (42501).
--
-- النتيجة على الجهاز: المستخدم يختار «٧ أيام» → الشاشة بتطلع خطأ والقيمة
-- بترجع زي ما هي. الصف موجود وشكله تمام، والحفظ مش شغال.
--
-- الإصلاح: منح UPDATE على العمود بس. مفيش تغيير في أي بيانات.
-- لازم يتشغّل بعد patch_132 (العمود لازم يكون موجود).
--
-- الرجوع: patch_137_privacy_default_disappearing_grant_ROLLBACK.sql
-- ============================================================

begin;

do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name = 'privacy_settings'
       and column_name = 'default_disappearing_seconds'
  ) then
    raise exception 'شغّل patch_132_default_disappearing.sql الأول — العمود مش موجود';
  end if;
end;
$$;

grant update (default_disappearing_seconds)
  on public.privacy_settings to authenticated;

commit;

-- التحقق بعد التطبيق:
--   select column_name, privilege_type
--     from information_schema.column_privileges
--    where table_name = 'privacy_settings'
--      and grantee = 'authenticated'
--      and column_name = 'default_disappearing_seconds';   -- UPDATE
--   -- جرّب من التطبيق: الخصوصية → «الرسائل المختفية الافتراضية» → «٧ أيام»
--   --   المفروض تتحفظ من غير خطأ، وتفضل موجودة بعد إعادة فتح الشاشة.

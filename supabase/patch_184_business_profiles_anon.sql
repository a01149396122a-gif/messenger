-- ============================================================
-- patch_184_business_profiles_anon.sql
-- DATE:       2026-12-31
-- STATUS:     DRAFT — جاهز، مش متطبّق
-- DEPENDS_ON: patch_173_business_accounts
-- TOUCHES:    public.business_profiles (سياسة + grants)
-- ROLLBACK:   patch_184_business_profiles_anon_ROLLBACK.sql
-- ============================================================
--
-- الثغرة: سياسة `business_profiles_public_read` في patch_173 اتكتبت
-- `for select using (true)` من غير `to authenticated`، ومن غير
-- `revoke ... from anon` — وحدها بين كل الجداول الشقيقة. النتيجة: اسم
-- العمل والعنوان والتليفون والمواعيد مقروءة **من غير حساب خالص**.
--
-- الكلاينت مش محتاج ده: كل قراءاته صف واحد بمُعرّف محدّد وهو داخل بحساب.
--
-- الإصلاح سطرين، صفر أثر على أي مسار شغال:
--   ١) السياسة تبقى لـ`authenticated` بس (`alter policy` — مش بنعيد
--      إنشاءها، فمفيش نافذة من غير سياسة).
--   ٢) `anon` يتشال منه أي صلاحية على الجدول.
--
-- آمن يتنفّذ أكتر من مرة.
-- ============================================================

begin;

alter policy business_profiles_public_read on public.business_profiles
  to authenticated;

revoke all on table public.business_profiles from anon;

commit;

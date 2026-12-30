-- ============================================================
-- patch_184_business_profiles_anon_ROLLBACK.sql
-- يرجّع الحالة اللي كانت قبل patch_184_business_profiles_anon.sql
--
-- تحذير: التراجع بيرجّع الثغرة (قراءة من غير حساب). متستخدمهوش إلا لو
-- الإصلاح كسر مسار حقيقي، وسجّل السبب.
-- ============================================================

begin;

alter policy business_profiles_public_read on public.business_profiles
  to public;

grant select on public.business_profiles to anon;

commit;

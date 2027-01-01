-- ============================================================
-- patch_191_security_hardening_ROLLBACK.sql
-- رجوع patch_191: سياسات business_profiles ترجع لـ`public`، ودالة
-- `can_see_profile_field_for` تتشال.
--
-- ⚠️ الرجوع بيرجّع السياسات لـ`public` — يعني قراءة أوسع. متستخدمهوش إلا
-- لو الإصلاح كسر مسار حقيقي، وسجّل السبب.
-- ============================================================

begin;

alter policy business_profiles_owner_insert on public.business_profiles to public;
alter policy business_profiles_owner_update on public.business_profiles to public;
alter policy business_profiles_owner_delete on public.business_profiles to public;

drop function if exists public.can_see_profile_field_for(uuid, uuid, text);

commit;

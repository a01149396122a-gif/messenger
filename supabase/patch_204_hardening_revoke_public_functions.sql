-- ============================================================
-- patch_204_hardening_revoke_public_functions.sql
-- DATE:       2027-01-01
-- STATUS:     DRAFT — **مكتوب، مش متطبّق**. القاعدة مش بتتكتب من الـCI
--             (`SUPABASE_DB_URL` قراءة فقط). التطبيق من Supabase SQL Editor.
-- DEPENDS_ON: patch_193 (ar_norm) · patch_105 (ar_norm_digits) ·
--             patch_081 (tg_call_session_touch) · patch_198 (guard_secrets)
-- TOUCHES:    صلاحيات ٤ دوال في public
-- ROLLBACK:   patch_204_hardening_revoke_public_functions_ROLLBACK.sql
-- ============================================================
-- الحالة اللي على القاعدة (قراءة 2027-01-01، رن db-inspect 53153186419):
-- أربع دوال في public عندها EXECUTE ضمني لـPUBLIC (grantee = 0).
--
-- **ولا واحدة منهم SECURITY DEFINER** — دول دوال عادية بالصلاحية
-- الافتراضية بتاعة Postgres (كل دالة جديدة بتتاخد PUBLIC EXECUTE).
-- يعني ده **تنظيف صلاحيات**، مش إغلاق تصعيد صلاحيات:
--
--   • ar_norm(text) · ar_norm_digits(text)
--     تطبيع نص عربي بحت (شيل التشكيل، توحيد الألف/الياء/التاء، تصغير،
--     وتحويل الأرقام العربية-الهندية). مفيش جدول، مفيش كتابة، IMMUTABLE.
--     **خطرهم صفر لو حد ناداهم**: أي حد يقدر يعمل نفس الشغل بـtranslate
--     و lower في استعلام عادي.
--     بس مش بنسحب منهم EXECUTE من غير grant: `ar_norm_digits` مستخدمة في
--     تعبير index (`messages_ar_norm_digits_trgm_idx`) وفي دوال البحث،
--     وصلاحية الدالة بتتفحص للمستخدم اللي بينفّذ الاستعلام — السحب من غير
--     grant كان بيكسر البحث للمستخدمين.
--
--   • tg_call_session_touch() · app_remote_config_guard_secrets()
--     الاتنين `RETURNS trigger`. Postgres بيرفض نداءهم بره سياق التريجر:
--     `ERROR: trigger functions can only be called as triggers`.
--     يعني حتى لو EXECUTE موجود، مفيش مسار نداء مباشر من العميل.
--
-- اللي بيعملوه لو حد ناداهم بره سياق التريجر: **مفيش** — الأول بيتعدّى
-- عليه خطأ من المحرّك نفسه، والتانيين تطبيع نص.
-- ============================================================

begin;

-- ١) تطبيع النص: يتشال من العامة، ويفضل متاح للمستخدمين المسجلين
--    (البحث و index expressions بيعتمدوا عليه).
revoke execute on function public.ar_norm(text) from public;
grant execute on function public.ar_norm(text) to authenticated, service_role;

revoke execute on function public.ar_norm_digits(text) from public;
grant execute on function public.ar_norm_digits(text) to authenticated, service_role;

-- ٢) دوال تريجر: مفيش داعي لأي EXECUTE. التريجرات بتنفّذها من غير
--    صلاحية دالة على المنادي.
revoke execute on function public.tg_call_session_touch() from public;
revoke execute on function public.app_remote_config_guard_secrets() from public;

commit;

-- ============================================================
--  patch_154 ROLLBACK — شيل الـRPCs
-- ============================================================
-- بيرجّع الحالة اللي كانت قبل patch_154: مفيش edit_message ولا
-- delete_message_for_everyone، والكلاينت القديم بيعتمد على update مباشر
-- على messages (اللي بيرجع 42501 أصلًا). يعني الرجوع بيعطّل الميزتين —
-- استخدمه بس لو الباتش عمل مشكلة أكبر.
-- ============================================================

begin;

drop function if exists public.edit_message(uuid, text);
drop function if exists public.delete_message_for_everyone(uuid);

commit;

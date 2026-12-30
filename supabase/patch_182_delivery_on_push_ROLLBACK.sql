-- ============================================================
-- patch_182_delivery_on_push_ROLLBACK.sql
-- يرجّع الحالة اللي كانت قبل patch_182_delivery_on_push.sql
-- ============================================================

begin;

-- الدالة دي بتتضاف بس؛ التراجع بيشيلها. مفيش بيانات اتغيرت.
drop function if exists public.mark_delivered_server(uuid, uuid, bigint);

commit;

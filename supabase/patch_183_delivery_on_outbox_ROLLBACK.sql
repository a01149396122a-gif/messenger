-- ============================================================
-- patch_183_delivery_on_outbox_ROLLBACK.sql
-- يرجّع الحالة اللي كانت قبل patch_183_delivery_on_outbox.sql
-- ============================================================

begin;

drop trigger if exists outbox_delivered on public.notification_outbox;
drop function if exists public.tg_outbox_delivered();

commit;

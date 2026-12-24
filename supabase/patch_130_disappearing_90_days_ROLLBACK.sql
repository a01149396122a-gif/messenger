-- patch_130_disappearing_90_days_ROLLBACK.sql
-- بيرجّع مجموعة القيم لمجموعة patch_086 (0 / 86400 / 604800).

begin;

update public.chats set disappearing_seconds = 0 where disappearing_seconds = 7776000;

alter table public.chats drop constraint if exists chats_disappearing_valid;
alter table public.chats add constraint chats_disappearing_valid
  check (disappearing_seconds in (0, 86400, 604800));

comment on column public.chats.disappearing_seconds is
  'مدة اختفاء الرسائل في المحادثة: 0 = مقفول، 86400 = ٢٤ ساعة، 604800 = ٧ أيام';

commit;

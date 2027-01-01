-- ============================================================
-- patch_132 — رجوع
-- ============================================================

begin;

drop trigger if exists chats_default_disappearing on public.chats;
drop function if exists public.tg_chat_default_disappearing();
alter table public.privacy_settings
  drop constraint if exists privacy_default_disappearing_values;
alter table public.privacy_settings
  drop column if exists default_disappearing_seconds;

commit;

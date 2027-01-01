-- patch_031_delete_account.sql
-- Applied 2026-12-20 16:22 EET (Africa/Cairo), before this file existed in the repo.
--
-- An account has to be able to delete itself, and its messages have to survive for
-- everyone else. Two foreign keys into auth.users had no delete action, which made
-- deleting a user row fail outright:
--   messages.sender_id  (NO ACTION)
--   chats.created_by    (NO ACTION)
-- Both columns become nullable and ON DELETE SET NULL. Every other reference to
-- auth.users already cascades (profiles, chat_members, device_tokens, reactions,
-- stars, invites, phone_hashes, sticker packs).
--
-- A chat outlives its creator, and a message outlives its sender: the row stays, the
-- person reference is cleared.

begin;

alter table public.messages alter column sender_id drop not null;
alter table public.messages drop constraint if exists messages_sender_id_fkey;
alter table public.messages add constraint messages_sender_id_fkey
  foreign key (sender_id) references auth.users(id) on delete set null;

alter table public.chats alter column created_by drop not null;
alter table public.chats drop constraint if exists chats_created_by_fkey;
alter table public.chats add constraint chats_created_by_fkey
  foreign key (created_by) references auth.users(id) on delete set null;

commit;

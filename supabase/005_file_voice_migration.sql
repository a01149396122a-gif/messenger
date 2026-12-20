-- 005_file_voice_migration.sql
-- Applied to mgfjceiordojeptwtspy on 2026-12-20 at about 08:09 EET, after patch_004_guards
-- and before patch_006_revision. It existed only as an editor payload at the time, so the
-- statements below are the exact text that ran.
--
-- What it does: widens messages.type to allow 'image' and 'file' (patch_007 later adds
-- 'voice'), and raises the chat-media bucket to 10 MB with no mime whitelist.
-- Rollback: 005_file_voice_migration_rollback.sql.

begin;
alter table public.messages drop constraint messages_type_check;
alter table public.messages add constraint messages_type_check
  check (type = any (array['text'::text, 'image'::text, 'file'::text, 'system'::text]));
update storage.buckets
   set file_size_limit = 10485760,
       allowed_mime_types = null
 where id = 'chat-media';
commit;

-- 005_file_voice_migration_rollback.sql
-- Paired rollback for 005_file_voice_migration.sql. Written at the time of the migration
-- (2026-12-20 08:08 EET) with the prior state captured live before the change.

-- Rollback for the photo/file migration applied 2026-12-20 ~08:09 EET
-- Project: mgfjceiordojeptwtspy (رسايل)
-- The migration only widened a CHECK constraint and raised a bucket limit.
-- Nothing was dropped, no column/policy/trigger changed. Data untouched.
-- Prior state captured live before the change:

-- 1) messages type check, prior definition:
--    CHECK ((type = ANY (ARRAY['text'::text, 'image'::text, 'system'::text])))
-- 2) storage bucket chat-media, prior values:
--    file_size_limit   = 1048576
--    allowed_mime_types = {image/jpeg,image/png,image/webp,audio/mp4,audio/aac,audio/ogg}
-- 3) messages rows at the time: 3 (chat 554e8cd5-f88f-4c29-967d-f8f1efa46085), all type 'text'

begin;
alter table public.messages drop constraint messages_type_check;
alter table public.messages add constraint messages_type_check
  check (type = any (array['text'::text, 'image'::text, 'system'::text]));

update storage.buckets
   set file_size_limit = 1048576,
       allowed_mime_types = array['image/jpeg','image/png','image/webp','audio/mp4','audio/aac','audio/ogg']
 where id = 'chat-media';
commit;

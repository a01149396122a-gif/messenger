-- patch_099_realtime_topic_fn.sql
-- Fixes patch_094: the topic check compared the raw `topic` column against 'avatars',
-- but the authorization row carries the Phoenix topic with its prefix, so an allowed user
-- was refused ("Unauthorized: You do not have permissions to read from this Channel topic").
-- Rebuilt on the pattern the working policies already use: realtime.topic(), no extension
-- condition (the extension value at join time is not 'postgres_changes').
--
-- Applied and verified live on 2026-12-21 with "Allow public access to channels" OFF:
--   avatars private join            -> ok
--   chat:<real chat id> private     -> ok
--   user:<uid> private              -> ok
--   chat:<random uuid> private      -> Unauthorized
--   reactions:<random uuid> private -> Unauthorized

begin;

drop policy if exists avatars_topic_read on realtime.messages;
create policy avatars_topic_read on realtime.messages for select to authenticated
using (
  realtime.topic() = 'avatars'
  and public.is_allowed((select auth.uid()))
);

drop policy if exists reactions_topic_read on realtime.messages;
create policy reactions_topic_read on realtime.messages for select to authenticated
using (
  realtime.topic() ~ '^reactions:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  and public.is_chat_member(substring(realtime.topic() from 11)::uuid)
);

commit;

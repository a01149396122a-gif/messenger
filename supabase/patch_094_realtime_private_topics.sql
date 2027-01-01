-- patch_094_realtime_private_topics.sql
-- Required before turning Realtime "Allow public access to channels" OFF.
--
-- Two subscriptions in the app are public channels today, so they bypass realtime.messages
-- entirely: 'avatars' and 'reactions:<chatId>' (lib/data/supabase_chat_repository.dart:370, :1482).
-- Making them private (RealtimeChannelConfig(private: true)) needs a SELECT policy for each topic,
-- otherwise the join is rejected.
--
-- The chat and user topics already have their policies (patch_002 / patch_007 / patch_032).
-- Apply this patch and ship the code change in the same release; turning the public-access switch
-- off without the code change stops avatar and reaction live updates.
--
-- Note on reactions: the chat channel already broadcasts reaction changes from a trigger
-- (patch_034), so the cleaner fix is to delete the postgres_changes subscription on
-- message_reactions and keep only the broadcast. The policy below is here so the private
-- subscription works either way; it is scoped to members of that chat.

begin;

-- avatars: any signed-in user who is allowed to use the app (same gate as profiles_public)
drop policy if exists avatars_topic_read on realtime.messages;
create policy avatars_topic_read
  on realtime.messages
  for select
  to authenticated
  using (
    realtime.messages.extension = 'postgres_changes'
    and realtime.messages.topic = 'avatars'
    and public.is_allowed((select auth.uid()))
  );

-- reactions:<chat_id>: members of that chat only
drop policy if exists reactions_topic_read on realtime.messages;
create policy reactions_topic_read
  on realtime.messages
  for select
  to authenticated
  using (
    realtime.messages.extension = 'postgres_changes'
    and realtime.messages.topic ~ '^reactions:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    and public.is_chat_member(substring(realtime.messages.topic from 11)::uuid)
  );

commit;

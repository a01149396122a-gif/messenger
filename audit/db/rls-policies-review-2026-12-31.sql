-- مراجعة سياسات الجداول اللي عندها سياسة واحدة — قراءة فقط.
-- الهدف: نشوف qual / with_check لكل سياسة ونحدد الواسع زيادة.

select tablename, policyname, cmd, roles,
       qual       as using_expression,
       with_check as check_expression
  from pg_policies
 where schemaname = 'public'
   and tablename in (
     'allowed_users','app_config','chat_invites','device_tokens',
     'invite_redemptions','link_previews','message_reactions','message_stars',
     'poll_options','poll_votes','polls','status_reactions','typing_state'
   )
 order by tablename, cmd, policyname;

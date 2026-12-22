-- patch_113_presence_last_seen_privacy.sql
-- ثغرة خصوصية: chat_presence كانت بترجّع آخر ظهور وأونلاين لأي عضو في
-- المحادثة من غير ما تفحص إعداد الخصوصية `last_seen`.
--
-- القاعدة اللي بيطبّقها باقي الكود (can_see_profile_field): أنا، أو مسموح
-- (everyone)، أو من جهات اتصال الخصوصية (contacts)، ومش متحاظرين. "محدش"
-- = مفيش معلومة.
--
-- الإصلاح: نفس الدالة، بس last_seen_bucket تبقى NULL و is_online تبقى false
-- لما الإعداد مايسمحش. الصفوف بتفضل موجودة — الأعضاء لازم يفضلوا ظاهرين،
-- الوقت بس هو اللي بيتحجب.
--
-- ونفس القاعدة على view `profiles_public` (كانت بترجّع last_seen_at و
-- avatar_url خام لكل حساب مفعّل بعد patch_092).

begin;

create or replace function public.chat_presence(p_chat uuid)
returns table (
  user_id          uuid,
  last_seen_bucket timestamptz,
  is_online        boolean
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select cm.user_id,
         case when public.can_see_profile_field(cm.user_id, 'last_seen')
              then date_trunc('minute', p.last_seen_at)
         end as last_seen_bucket,
         case when public.can_see_profile_field(cm.user_id, 'last_seen')
              then coalesce(p.last_seen_at > now() - interval '2 minutes', false)
              else false
         end as is_online
    from public.chat_members cm
    join public.profiles p on p.id = cm.user_id
   where cm.chat_id = p_chat
     and public.is_chat_member(p_chat)
   order by cm.user_id;
$$;

revoke execute on function public.chat_presence(uuid) from public, anon;
grant  execute on function public.chat_presence(uuid) to authenticated;

create or replace view public.profiles_public
with (security_invoker = true) as
select p.id,
       p.username,
       p.display_name,
       case when public.can_see_profile_field(p.id, 'profile_photo')
            then p.avatar_url end as avatar_url,
       case when public.can_see_profile_field(p.id, 'last_seen')
            then p.last_seen_at end as last_seen_at
  from public.profiles p
 where p.username is not null
   and public.is_allowed((select auth.uid()));

commit;

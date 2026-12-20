-- patch_045_profiles_column_reads.sql
-- تقليل البيانات المقروءة من profiles: مفيش phone_hash، ومفيش last_seen_at
-- بالدقة الكاملة. الحضور بقى من دالة بتدي دقيقة تقريب + "أونلاين" بولياني.
--
-- اللي بيتغيّر:
--   1. revoke select على الجدول، وبعدها grant للأعمدة دي بس:
--      id, username, display_name, avatar_url, onboarded, created_at.
--   2. دالة public.chat_presence(p_chat) للـ authenticated: بترجّع حضور
--      أعضاء محادثة انت عضو فيها بس، بدقة دقيقة + is_online (آخر دقيقتين).
--
-- اللي ممكن يتأثر (اقرا ده قبل التطبيق):
--   - الكلاينت بيقرا profiles بـ select() يعني كل الأعمدة في مكانين:
--       lib/data/supabase_chat_repository.dart:30  (loadUser)
--       lib/data/supabase_chat_repository.dart:39  (findByUsername)
--     لازم يتغيّروا لـ .select('id, username, display_name, avatar_url, onboarded')
--     **قبل** تطبيق الباتش، وإلا تحميل البروفايل هيفشل بـ
--     "permission denied for column last_seen_at".
--   - view chat_list (security_invoker) بيقرا username/display_name/avatar_url
--     بس → شغال زي ما هو.
--   - search_messages و match_contacts (SECURITY DEFINER) مش بيتأثروا.
--   - الريليه/دالة الإشعارات بتقرا last_seen_at بمفتاح الخدمة → مش بيتأثر.
--   - لو التطبيق بيعرض "آخر ظهور" من profiles.last_seen_at، يتحوّل لـ
--     chat_presence(p_chat) اللي جوه المحادثة.
--
-- التحقق بعد التطبيق:
--   -- من حساب مسجل:
--   select id, username, display_name, avatar_url from public.profiles limit 1;  -- يشتغل
--   select last_seen_at from public.profiles limit 1;                            -- permission denied
--   select * from public.profiles limit 1;                                       -- permission denied
--   select * from public.chat_list limit 1;                                      -- يشتغل
--   select * from public.chat_presence('<chat_id>');                             -- يشتغل للأعضاء بس

begin;

revoke select on public.profiles from authenticated;

grant select (id, username, display_name, avatar_url, onboarded, created_at)
  on public.profiles to authenticated;

create or replace function public.chat_presence(p_chat uuid)
returns table (
  user_id         uuid,
  last_seen_bucket timestamptz,
  is_online       boolean
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select cm.user_id,
         date_trunc('minute', p.last_seen_at) as last_seen_bucket,
         coalesce(p.last_seen_at > now() - interval '2 minutes', false) as is_online
    from public.chat_members cm
    join public.profiles p on p.id = cm.user_id
   where cm.chat_id = p_chat
     and public.is_chat_member(p_chat)
   order by cm.user_id;
$$;

revoke execute on function public.chat_presence(uuid) from public, anon;
grant  execute on function public.chat_presence(uuid) to authenticated;

commit;

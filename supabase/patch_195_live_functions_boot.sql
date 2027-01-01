-- patch_195_live_functions_boot.sql
-- boot_snapshot / boot_extras
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- boot_snapshot ----------
CREATE OR REPLACE FUNCTION public.boot_snapshot()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select jsonb_build_object(
 'chats', coalesce((
 select jsonb_agg(to_jsonb(cl) - 'direct_key'
 order by cl.last_message_at desc nulls last, cl.id desc)
 from (
 select *
 from public.chat_list
 order by last_message_at desc nulls last, id desc
 limit 40
 ) cl
 ), '[]'::jsonb),
 'flags', coalesce((select jsonb_agg(to_jsonb(f)) from public.my_chat_flags() f), '[]'::jsonb),
 'blocked', coalesce((select jsonb_agg(to_jsonb(b)) from public.list_blocked_users() b), '[]'::jsonb),
 'privacy', (select to_jsonb(ps) from public.privacy_settings ps where ps.user_id = (select auth.uid())),
 'account_state', public.my_account_state()
 );
$function$;
revoke all on function public.boot_snapshot() from public, anon, authenticated;
grant execute on function public.boot_snapshot() to authenticated;

-- ---------- boot_extras ----------
CREATE OR REPLACE FUNCTION public.boot_extras()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
AS $function$
 with me as (select auth.uid() as uid)
 select jsonb_build_object(
 'me', (
 select jsonb_build_object(
 'id', p.id,
 'username', p.username,
 'display_name', p.display_name,
 'onboarded', p.onboarded,
 'avatar_url', pp.avatar_url
 )
 from public.profiles p
 left join public.profiles_public pp on pp.id = p.id
 where p.id = (select uid from me)
 ),
 'blocked', coalesce(
 (select jsonb_agg(b.blocked_id)
 from public.blocked_users b
 where b.blocker_id = (select uid from me)),
 '[]'::jsonb
 ),
 'privacy', coalesce(
 (select jsonb_build_object(
 'last_seen', s.last_seen,
 'profile_photo', s.profile_photo,
 'about', s.about,
 'status', s.status,
 'groups_add', s.groups_add,
 'read_receipts', s.read_receipts,
 'default_disappearing_seconds', s.default_disappearing_seconds,
 'media_auto_download', s.media_auto_download
 )
 from public.privacy_settings s
 where s.user_id = (select uid from me)),
 '{}'::jsonb
 )
 );
$function$;
revoke all on function public.boot_extras() from public, anon, authenticated;
grant execute on function public.boot_extras() to authenticated;

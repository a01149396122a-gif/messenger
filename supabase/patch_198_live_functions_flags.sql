-- patch_198_live_functions_flags.sql
-- دوال الإعدادات والتحديث والبروفايل
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- allow_new_signup ----------
CREATE OR REPLACE FUNCTION public.allow_new_signup()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 insert into public.allowed_users (user_id, email, note)
 values (new.id, new.email, 'auto: تسجيل مفتوح')
 on conflict (user_id) do nothing;
 return new;
 end $function$;
revoke all on function public.allow_new_signup() from public, anon, authenticated;

-- ---------- app_update_feed ----------
CREATE OR REPLACE FUNCTION public.app_update_feed()
 RETURNS TABLE(latest_build integer, download_url text, download_size bigint, download_sha256 text, min_supported_build integer)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select latest_build, download_url, download_size, download_sha256, min_supported_build
 from public.app_config where id = 1;
$function$;
revoke all on function public.app_update_feed() from public, anon, authenticated;
grant execute on function public.app_update_feed() to anon;
grant execute on function public.app_update_feed() to authenticated;

-- ---------- app_remote_config_guard_secrets ----------
CREATE OR REPLACE FUNCTION public.app_remote_config_guard_secrets()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_path text;
begin
 for v_path in
 with recursive walk(path, val) as (
 select '{}'::text[], new.payload
 union all
 select w.path || e.key, e.value
 from walk w
 cross join lateral jsonb_each(
 case when jsonb_typeof(w.val) = 'object' then w.val else '{}'::jsonb end
 ) e
 )
 select array_to_string(path, '.')
 from walk
 where array_to_string(path, '.') ~* '(api_?key|secret|token|password|credential|private_key)'
 loop
 raise exception 'payload ممنوع يحتوي على سر: %', v_path;
 end loop;
 return new;
end;
$function$;
-- الصلاحيات: الافتراضي (PUBLIC EXECUTE) — مطابق للايف.

-- ---------- publish_app_update ----------
CREATE OR REPLACE FUNCTION public.publish_app_update(p_build integer, p_version text, p_url text, p_sha256 text, p_size bigint, p_notes text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
 if auth.uid() is not null and not public.is_app_owner() then
 raise exception 'not allowed: owner only';
 end if;
 update public.app_config set
 latest_build = p_build, latest_version = p_version, download_url = p_url,
 download_sha256 = lower(p_sha256), download_size = p_size,
 release_notes = coalesce(p_notes, release_notes), updated_at = now()
 where id = 1;
 if not found then
 insert into public.app_config (id, min_supported_build, latest_build, latest_version, download_url, download_sha256, download_size, release_notes, updated_at)
 values (1, 1, p_build, p_version, p_url, lower(p_sha256), p_size, coalesce(p_notes,''), now());
 end if;
end $function$;
revoke all on function public.publish_app_update(p_build integer, p_version text, p_url text, p_sha256 text, p_size bigint, p_notes text) from public, anon, authenticated;
grant execute on function public.publish_app_update(p_build integer, p_version text, p_url text, p_sha256 text, p_size bigint, p_notes text) to authenticated;
grant execute on function public.publish_app_update(p_build integer, p_version text, p_url text, p_sha256 text, p_size bigint, p_notes text) to service_role;

-- ---------- profile_avatar_url ----------
CREATE OR REPLACE FUNCTION public.profile_avatar_url(p_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select case when public.can_see_profile_field(p_id,'profile_photo') then p.avatar_url end
 from public.profiles p where p.id = p_id and public.is_allowed((select auth.uid())); $function$;
revoke all on function public.profile_avatar_url(p_id uuid) from public, anon, authenticated;
grant execute on function public.profile_avatar_url(p_id uuid) to authenticated;

-- ---------- profile_last_seen_at ----------
CREATE OR REPLACE FUNCTION public.profile_last_seen_at(p_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ select case when public.can_see_profile_field(p_id,'last_seen') then p.last_seen_at end
 from public.profiles p where p.id = p_id and public.is_allowed((select auth.uid())); $function$;
revoke all on function public.profile_last_seen_at(p_id uuid) from public, anon, authenticated;
grant execute on function public.profile_last_seen_at(p_id uuid) to authenticated;

-- patch_196_live_functions_media.sql
-- دوال الميديا والتنظيف والريتري
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- media_reserved_bytes ----------
CREATE OR REPLACE FUNCTION public.media_reserved_bytes(p_path text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
 with p as (
 select split_part(coalesce(p_path, ''), '/', 1) as kind,
 split_part(coalesce(p_path, ''), '/', 2) as seg2,
 split_part(coalesce(p_path, ''), '/', 3) as seg3
 ), me as (
 select coalesce((select auth.uid())::text, '') as uid,
 coalesce((select auth.role()), '') as role
 )
 select coalesce(
 (select o.bytes::bigint
 from public.media_storage_objects o, p, me
 where o.path = p_path
 and (me.role = 'service_role'
 or (p.kind = 'chat' and p.seg3 = me.uid)
 or (p.kind in ('status', 'avatar') and p.seg2 = me.uid))),
 0::bigint
 );
$function$;
revoke all on function public.media_reserved_bytes(p_path text) from public, anon, authenticated;
grant execute on function public.media_reserved_bytes(p_path text) to authenticated;
grant execute on function public.media_reserved_bytes(p_path text) to service_role;

-- ---------- sweep_expired_media ----------
CREATE OR REPLACE FUNCTION public.sweep_expired_media(p_days integer DEFAULT 90)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'storage', 'pg_temp'
AS $function$
declare
 v_marked int := 0;
 v_paths text[] := '{}';
 r record;
begin
 for r in
 select m.id, m.metadata ->> 'path' as path, m.metadata ->> 'thumb' as thumb
 from public.messages m
 where m.deleted_at is null
 and m.metadata ? 'path'
 and (m.metadata ->> 'media_expired') is null
 and m.created_at < now() - make_interval(days => p_days)
 loop
 update public.messages
 set metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object('media_expired', true)
 where id = r.id;
 v_marked := v_marked + 1;
 if r.path is not null then v_paths := v_paths || r.path; end if;
 if r.thumb is not null then v_paths := v_paths || r.thumb; end if;
 end loop;

 if array_length(v_paths, 1) is not null then
 perform private.post_media_delete('chat-media', v_paths);
 end if;

 return jsonb_build_object('marked', v_marked, 'queued_for_delete', coalesce(array_length(v_paths, 1), 0), 'days', p_days);
end;
$function$;
revoke all on function public.sweep_expired_media(p_days integer) from public, anon, authenticated;
grant execute on function public.sweep_expired_media(p_days integer) to service_role;

-- ---------- sweep_open_calls ----------
CREATE OR REPLACE FUNCTION public.sweep_open_calls()
 RETURNS TABLE(closed_ringing integer, stamped_accepted integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_ringing int := 0;
 v_accepted int := 0;
begin
 with closed as (
 update public.call_sessions
 set status = 'missed',
 end_reason = 'no_answer',
 ended_at = started_at + interval '60 seconds'
 where status = 'ringing'
 and started_at < now() - interval '60 seconds'
 returning 1
 )
 select count(*) into v_ringing from closed;

 -- المكالمة الحية بتبعت نبضة كل 20 ثانية (call_service: _repo.heartbeat) وبتحدّث
 -- updated_at. فالمعيار هو سكون النبضة (90 ثانية = 4 نبضات ضايعة)، مش عمر
 -- المكالمة — عشان مكالمة 15 دقيقة شغالة ما تتقفلش.
 with stamped as (
 update public.call_sessions
 set status = 'ended',
 end_reason = 'stale',
 ended_at = now()
 where status = 'accepted'
 and ended_at is null
 and coalesce(updated_at, answered_at, started_at) < now() - interval '90 seconds'
 returning 1
 )
 select count(*) into v_accepted from stamped;

 return query select v_ringing, v_accepted;
end;
$function$;
revoke all on function public.sweep_open_calls() from public, anon, authenticated;
grant execute on function public.sweep_open_calls() to service_role;

-- ---------- retry_push ----------
CREATE OR REPLACE FUNCTION public.retry_push()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 cfg private.push_config;
 v_sent int := 0;
 r record;
begin
 select * into cfg from private.push_config where id;
 if cfg.url is null or cfg.url = '' or cfg.secret is null or char_length(cfg.secret) < 24 then
 return 0;
 end if;

 for r in
 select m.id
 from public.messages m
 where m.deleted_at is null
 and m.type <> 'system'
 and m.created_at > now() - interval '10 minutes'
 and not exists (select 1 from public.push_sent p where p.message_id = m.id)
 loop
 perform net.http_post(
 url := cfg.url,
 headers := jsonb_strip_nulls(jsonb_build_object(
 'Content-Type', 'application/json',
 'x-webhook-secret', cfg.secret,
 'apikey', cfg.apikey,
 'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end
 )),
 body := jsonb_build_object('type', 'INSERT', 'table', 'messages', 'message_id', r.id),
 timeout_milliseconds := 5000
 );
 v_sent := v_sent + 1;
 end loop;

 return v_sent;
end;
$function$;
revoke all on function public.retry_push() from public, anon, authenticated;
grant execute on function public.retry_push() to service_role;

-- ---------- upload_start_rate_ok ----------
CREATE OR REPLACE FUNCTION public.upload_start_rate_ok()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_me uuid := (select auth.uid());
begin
 if v_me is null then
 return false;
 end if;
 return private.bump_rate('upload_start:' || v_me::text, 60, interval '1 hour');
end;
$function$;
revoke all on function public.upload_start_rate_ok() from public, anon, authenticated;
grant execute on function public.upload_start_rate_ok() to authenticated;
grant execute on function public.upload_start_rate_ok() to service_role;
CREATE OR REPLACE FUNCTION public.upload_start_rate_ok(p_user uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_me uuid := coalesce(p_user, (select auth.uid()));
begin
 if v_me is null then
 return false;
 end if;
 return private.bump_rate('upload_start:' || v_me::text, 60, interval '1 hour');
end;
$function$;
revoke all on function public.upload_start_rate_ok(p_user uuid) from public, anon, authenticated;
grant execute on function public.upload_start_rate_ok(p_user uuid) to authenticated;
grant execute on function public.upload_start_rate_ok(p_user uuid) to service_role;

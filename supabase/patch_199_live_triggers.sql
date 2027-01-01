-- patch_199_live_triggers.sql
-- دوال التريجر اللي كانت لايف بس
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- tg_broadcast_typing ----------
CREATE OR REPLACE FUNCTION public.tg_broadcast_typing()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 begin
 perform realtime.send(
 jsonb_build_object(
 'chat_id', new.chat_id,
 'user_id', new.user_id,
 'updated_at', new.updated_at,
 'event', tg_op
 ),
 'typing',
 'chat:' || new.chat_id::text,
 true
 );
 exception when others then null;
 end;
 return null;
end;
$function$;
revoke all on function public.tg_broadcast_typing() from public, anon, authenticated;

-- ---------- tg_call_blocked ----------
CREATE OR REPLACE FUNCTION public.tg_call_blocked()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if exists (
 select 1 from public.blocked_users b
 where (b.blocker_id = new.caller_id and b.blocked_id = new.callee_id)
 or (b.blocker_id = new.callee_id and b.blocked_id = new.caller_id)
 ) then
 raise exception 'مش مسموح تعمل مكالمة مع المستخدم ده' using errcode = '42501';
 end if;
 return new;
end; $function$;
revoke all on function public.tg_call_blocked() from public, anon, authenticated;

-- ---------- tg_call_set_duration ----------
CREATE OR REPLACE FUNCTION public.tg_call_set_duration()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if new.status in ('ended','missed','declined','failed','canceled')
 and new.answered_at is not null and new.duration_seconds is null then
 new.duration_seconds := greatest(0, extract(epoch from (coalesce(new.ended_at, now()) - new.answered_at))::int);
 end if;
 return new;
end; $function$;
revoke all on function public.tg_call_set_duration() from public, anon, authenticated;

-- ---------- tg_messages_unread_count ----------
CREATE OR REPLACE FUNCTION public.tg_messages_unread_count()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 with grouped as (
 select m.chat_id,
 m.sender_id,
 count(*)::int as n
 from new_rows m
 group by m.chat_id, m.sender_id
 ),
 targets as (
 select g.chat_id,
 cm.user_id,
 sum(g.n)::int as added
 from grouped g
 join public.chat_members cm
 on cm.chat_id = g.chat_id
 and (g.sender_id is null or cm.user_id <> g.sender_id)
 group by g.chat_id, cm.user_id
 )
 update public.chat_members cm
 set unread_count = cm.unread_count + t.added
 from targets t
 where cm.chat_id = t.chat_id
 and cm.user_id = t.user_id;

 return null;
end;
$function$;
revoke all on function public.tg_messages_unread_count() from public, anon, authenticated;

-- ---------- tg_sticker_pack_limit ----------
CREATE OR REPLACE FUNCTION public.tg_sticker_pack_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_count int;
begin
 select count(*) into v_count from public.stickers where pack_id = new.pack_id;
 if v_count >= 120 then
 raise exception 'الحزمة وصلت الحد الأقصى ١٢٠ ملصق — مش ممكن تضيف أكتر'
 using errcode = '23514';
 end if;
 return new;
end;
$function$;
revoke all on function public.tg_sticker_pack_limit() from public, anon, authenticated;

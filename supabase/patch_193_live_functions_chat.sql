-- patch_193_live_functions_chat.sql
-- دوال المحادثة والملف الشخصي اللي كانت لايف بس
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- leave_chat ----------
CREATE OR REPLACE FUNCTION public.leave_chat(p_chat uuid, p_heir uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_me uuid := (select auth.uid());
 v_role text;
 v_members int;
 v_heir_role text;
begin
 if v_me is null then raise exception 'not signed in'; end if;

 select m.role into v_role
 from public.chat_members m
 where m.chat_id = p_chat and m.user_id = v_me;
 if v_role is null then
 raise exception 'انت مش عضو في المجموعة' using errcode = '42501';
 end if;

 -- عضو عادي: نفس مسار المغادرة القديم بالحرف.
 if v_role <> 'owner' then
 if p_heir is not null then
 raise exception 'الأعضاء العاديين ما يقدروش يحددوا مالك' using errcode = '22023';
 end if;
 perform public.remove_chat_member(p_chat, v_me);
 return;
 end if;

 select count(*) into v_members
 from public.chat_members where chat_id = p_chat;

 if v_members <= 1 then
 raise exception 'انت آخر عضو في المجموعة — مفيش حد تتنازل له' using errcode = '22023';
 end if;
 if p_heir is null then
 raise exception 'لازم تحدد مين يبقى مالك المجموعة' using errcode = '22023';
 end if;
 if p_heir = v_me then
 raise exception 'ما ينفعش تحوّل الملكية لنفسك' using errcode = '22023';
 end if;

 select m.role into v_heir_role
 from public.chat_members m
 where m.chat_id = p_chat and m.user_id = p_heir;
 if v_heir_role is null then
 raise exception 'العضو اللي اخترته مش في المجموعة' using errcode = '22023';
 end if;

 -- الوريث يبقى owner الأول، وبعدها المغادرة (اللي بتشوف owner تاني فبتسمح).
 update public.chat_members
 set role = 'owner'
 where chat_id = p_chat and user_id = p_heir;

 perform public.remove_chat_member(p_chat, v_me);
end;
$function$;
revoke all on function public.leave_chat(p_chat uuid, p_heir uuid) from public, anon, authenticated;
grant execute on function public.leave_chat(p_chat uuid, p_heir uuid) to authenticated;

-- ---------- rename_username ----------
CREATE OR REPLACE FUNCTION public.rename_username(p_username text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_me uuid := (select auth.uid());
 v_name text := lower(trim(coalesce(p_username, '')));
 v_old text;
 v_changed timestamptz;
 v_next timestamptz;
begin
 if v_me is null then
 raise exception 'لازم تسجل دخول الأول' using errcode = '28000';
 end if;
 if not public.is_allowed(v_me) then
 raise exception 'حسابك مش مفعّل بعد' using errcode = '42501';
 end if;

 if v_name !~ '^[a-z0-9_]{3,20}$' then
 raise exception 'اسم المستخدم لازم يكون من 3 لـ20 حرف، حروف إنجليزية صغيرة أو أرقام أو _ بس'
 using errcode = '22023';
 end if;

 select username, username_changed_at into v_old, v_changed
 from public.profiles where id = v_me;
 if v_old is null then
 raise exception 'مفيش بروفايل للحساب ده' using errcode = 'P0002';
 end if;

 if v_name = v_old then
 return v_old;
 end if;

 if v_changed is not null and v_changed > now() - interval '30 days' then
 v_next := v_changed + interval '30 days';
 raise exception 'تقدر تغيّر اسم المستخدم مرة كل 30 يوم. التغيير الجاي متاح في %',
 to_char(v_next at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC'
 using errcode = 'P0001';
 end if;

 begin
 update public.profiles
 set username = v_name, username_changed_at = now()
 where id = v_me;
 exception when unique_violation then
 raise exception 'اسم المستخدم "%" محجوز، جرّب اسم تاني', v_name using errcode = '23505';
 end;

 return v_name;
end;
$function$;
revoke all on function public.rename_username(p_username text) from public, anon, authenticated;
grant execute on function public.rename_username(p_username text) to authenticated;

-- ---------- list_blocked_users ----------
CREATE OR REPLACE FUNCTION public.list_blocked_users()
 RETURNS TABLE(user_id uuid, username text, display_name text, avatar_url text, blocked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select b.blocked_id, p.username, p.display_name, public.profile_avatar_url(b.blocked_id), b.created_at
 from public.blocked_users b
 left join public.profiles p on p.id = b.blocked_id
 where b.blocker_id = (select auth.uid())
 order by b.created_at desc;
$function$;
revoke all on function public.list_blocked_users() from public, anon, authenticated;
grant execute on function public.list_blocked_users() to authenticated;

-- ---------- message_preview ----------
CREATE OR REPLACE FUNCTION public.message_preview(p_message_id uuid)
 RETURNS TABLE(chat_id uuid, sender_name text, preview text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'private', 'pg_temp'
AS $function$
declare
 v_me uuid := (select auth.uid());
 v_msg public.messages;
 v_name text;
begin
 if v_me is null then raise exception 'not signed in'; end if;
 if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

 if not private.bump_rate('preview:' || v_me::text, 120, interval '1 minute') then
 perform private.raise_rate_limited(60);
 end if;

 select * into v_msg from public.messages where id = p_message_id;
 if v_msg.id is null then return; end if;
 if not public.is_chat_member(v_msg.chat_id) then raise exception 'not a member'; end if;

 if v_msg.sender_id is null then
 v_name := 'حساب محذوف';
 else
 select coalesce(p.display_name, p.username, '') into v_name
 from public.profiles p where p.id = v_msg.sender_id;
 end if;

 return query select v_msg.chat_id,
 coalesce(v_name, ''),
 case when v_msg.deleted_at is not null then 'رسالة محذوفة'
 else left(v_msg.content, 140) end;
end;
$function$;
revoke all on function public.message_preview(p_message_id uuid) from public, anon, authenticated;
grant execute on function public.message_preview(p_message_id uuid) to authenticated;

-- ---------- chat_ceilings ----------
CREATE OR REPLACE FUNCTION public.chat_ceilings(p_chat uuid)
 RETURNS TABLE(delivered bigint, read_seq bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select
 case
 when c.type = 'group' then coalesce((
 select min(cm.last_delivered_seq)
 from public.chat_members cm
 where cm.chat_id = c.id and cm.user_id <> (select auth.uid())), 0)
 else coalesce((
 select max(cm.last_delivered_seq)
 from public.chat_members cm
 where cm.chat_id = c.id and cm.user_id <> (select auth.uid())), 0)
 end as delivered,
 case
 when c.type = 'group' then coalesce((
 select min(cm.last_read_seq)
 from public.chat_members cm
 left join public.privacy_settings ps on ps.user_id = cm.user_id
 where cm.chat_id = c.id
 and cm.user_id <> (select auth.uid())
 and coalesce(ps.read_receipts, true)), 0)
 else coalesce((
 select max(case when coalesce(ps.read_receipts, true)
 then cm.last_read_seq else 0 end)
 from public.chat_members cm
 left join public.privacy_settings ps on ps.user_id = cm.user_id
 where cm.chat_id = c.id and cm.user_id <> (select auth.uid())), 0)
 end as read_seq
 from public.chats c
 where c.id = p_chat
 and public.is_chat_member(p_chat)
 and (select auth.uid()) is not null;
$function$;
revoke all on function public.chat_ceilings(p_chat uuid) from public, anon, authenticated;
grant execute on function public.chat_ceilings(p_chat uuid) to authenticated;

-- ---------- chat_open_state ----------
CREATE OR REPLACE FUNCTION public.chat_open_state(p_chat uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select jsonb_build_object(
 'chat_id', p_chat,
 'delivery_ceiling', public.chat_delivery_ceiling(p_chat),
 'read_ceiling', public.chat_read_ceiling(p_chat),
 'pinned', coalesce((select jsonb_agg(to_jsonb(x)) from public.my_pinned_messages(p_chat) x), '[]'::jsonb)
 );
$function$;
revoke all on function public.chat_open_state(p_chat uuid) from public, anon, authenticated;
grant execute on function public.chat_open_state(p_chat uuid) to authenticated;

-- ---------- toggle_status_reaction ----------
CREATE OR REPLACE FUNCTION public.toggle_status_reaction(p_status uuid, p_emoji text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_me uuid := (select auth.uid());
 v_author uuid;
 v_live boolean;
 v_emoji text := nullif(btrim(coalesce(p_emoji, '')), '');
 v_old text;
begin
 if v_me is null then raise exception 'not signed in'; end if;
 if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;

 select s.user_id, (s.expires_at > now())
 into v_author, v_live
 from public.statuses s
 where s.id = p_status;

 if v_author is null then raise exception 'الحالة مش موجودة'; end if;
 if not v_live then raise exception 'الحالة انتهت'; end if;
 if v_author = v_me then raise exception 'مش بتتفاعل مع حالتك'; end if;
 if not public.can_see_status(v_author) then
 raise exception 'الحالة دي مش متاحة لك';
 end if;

 select emoji into v_old
 from public.status_reactions
 where status_id = p_status and user_id = v_me;

 if v_emoji is null or v_emoji = v_old then
 delete from public.status_reactions
 where status_id = p_status and user_id = v_me;
 return null;
 end if;

 insert into public.status_reactions (status_id, user_id, emoji)
 values (p_status, v_me, v_emoji)
 on conflict (status_id, user_id) do update set emoji = excluded.emoji;

 return v_emoji;
end;
$function$;
revoke all on function public.toggle_status_reaction(p_status uuid, p_emoji text) from public, anon, authenticated;
grant execute on function public.toggle_status_reaction(p_status uuid, p_emoji text) to authenticated;

-- ---------- ar_norm ----------
CREATE OR REPLACE FUNCTION public.ar_norm(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE PARALLEL SAFE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select lower(
 translate(
 regexp_replace(coalesce(p_text, ''), '[\u064B-\u0652\u0670\u0640]', '', 'g'),
 'أإآٱىةؤئ',
 'اااايهوي'
 )
 );
$function$;
-- الصلاحيات: الافتراضي (PUBLIC EXECUTE) — مطابق للايف.

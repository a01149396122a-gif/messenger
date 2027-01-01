-- patch_194_live_functions_mark_read.sql
-- دوال القراءة/التسليم بالدفعة
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- mark_read_batch ----------
CREATE OR REPLACE FUNCTION public.mark_read_batch(p_chat_ids uuid[], p_seqs integer[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_me uuid := (select auth.uid());
 n int := 0;
 i int;
 c int := coalesce(array_length(p_chat_ids,1), 0);
begin
 if v_me is null then
 raise exception 'not signed in' using errcode = '28000';
 end if;
 if c <> coalesce(array_length(p_seqs,1), 0) then
 raise exception 'length mismatch' using errcode = '22023';
 end if;
 if c > 100 then
 raise exception 'too many chats in one call: % (max 100)', c using errcode = '22023';
 end if;
 for i in 1..c loop
 if p_chat_ids[i] is null then continue; end if;
 if not exists (
 select 1 from public.chat_members m
 where m.chat_id = p_chat_ids[i] and m.user_id = v_me
 ) then continue; end if;
 perform public.mark_read(p_chat_ids[i], p_seqs[i]::bigint);
 n := n + 1;
 end loop;
 return n;
end $function$;
revoke all on function public.mark_read_batch(p_chat_ids uuid[], p_seqs integer[]) from public, anon, authenticated;
grant execute on function public.mark_read_batch(p_chat_ids uuid[], p_seqs integer[]) to authenticated;

-- ---------- mark_delivered_batch ----------
CREATE OR REPLACE FUNCTION public.mark_delivered_batch(p_chat_ids uuid[], p_seqs integer[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_me uuid := (select auth.uid());
 n int := 0;
 i int;
 c int := coalesce(array_length(p_chat_ids,1), 0);
begin
 if v_me is null then
 raise exception 'not signed in' using errcode = '28000';
 end if;
 if c <> coalesce(array_length(p_seqs,1), 0) then
 raise exception 'length mismatch' using errcode = '22023';
 end if;
 if c > 100 then
 raise exception 'too many chats in one call: % (max 100)', c using errcode = '22023';
 end if;
 for i in 1..c loop
 if p_chat_ids[i] is null then continue; end if;
 if not exists (
 select 1 from public.chat_members m
 where m.chat_id = p_chat_ids[i] and m.user_id = v_me
 ) then continue; end if;
 perform public.mark_delivered(p_chat_ids[i], p_seqs[i]::bigint);
 n := n + 1;
 end loop;
 return n;
end $function$;
revoke all on function public.mark_delivered_batch(p_chat_ids uuid[], p_seqs integer[]) from public, anon, authenticated;
grant execute on function public.mark_delivered_batch(p_chat_ids uuid[], p_seqs integer[]) to authenticated;

-- ---------- mark_chats_read ----------
CREATE OR REPLACE FUNCTION public.mark_chats_read(p_chats uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_me uuid := (select auth.uid());
 v_count integer := 0;
begin
 if v_me is null then
 raise exception 'not signed in' using errcode = '28000';
 end if;
 if p_chats is null or array_length(p_chats, 1) is null then
 return 0;
 end if;
 if array_length(p_chats, 1) > 200 then
 raise exception 'too many chats' using errcode = '22023';
 end if;

 with updated as (
 update public.chat_members cm
 set last_read_seq = greatest(coalesce(cm.last_read_seq, 0), c.seq)
 from public.chats c
 where c.id = cm.chat_id
 and cm.user_id = v_me
 and cm.chat_id = any (p_chats)
 and coalesce(cm.last_read_seq, 0) < c.seq
 returning 1
 )
 select count(*) into v_count from updated;

 return v_count;
end;
$function$;
revoke all on function public.mark_chats_read(p_chats uuid[]) from public, anon, authenticated;
grant execute on function public.mark_chats_read(p_chats uuid[]) to authenticated;

-- ---------- mark_read_with_ceiling ----------
CREATE OR REPLACE FUNCTION public.mark_read_with_ceiling(p_chat uuid, p_seq bigint)
 RETURNS TABLE(applied bigint, chat_seq bigint)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_me uuid := (select auth.uid());
 v_chat_seq bigint;
 v_new bigint;
 v_receipts boolean;
begin
 if v_me is null then raise exception 'not signed in'; end if;
 if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;
 select seq into v_chat_seq from public.chats where id = p_chat;
 if v_chat_seq is null then raise exception 'chat not found'; end if;

 select read_receipts into v_receipts
 from public.privacy_settings where user_id = v_me for share;

 update public.chat_members
 set last_delivered_seq = greatest(
 coalesce(last_delivered_seq, 0),
 least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
 ),
 last_read_seq = case
 when v_receipts is false then last_read_seq
 else greatest(
 coalesce(last_read_seq, 0),
 least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
 )
 end
 where chat_id = p_chat and user_id = v_me
 returning last_read_seq into v_new;

 -- العدّاد يتبع last_read_seq الناتج، فمايفضلش رقم قديم.
 update public.chat_members
 set unread_count = greatest(v_chat_seq - coalesce(last_read_seq, 0), 0)::int,
 last_read_at = now()
 where chat_id = p_chat and user_id = v_me;

 applied := coalesce(v_new, 0);
 chat_seq := v_chat_seq;
 return next;
end;
$function$;
revoke all on function public.mark_read_with_ceiling(p_chat uuid, p_seq bigint) from public, anon, authenticated;
grant execute on function public.mark_read_with_ceiling(p_chat uuid, p_seq bigint) to authenticated;

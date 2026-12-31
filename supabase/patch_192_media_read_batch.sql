-- patch_192_media_read_batch.sql
-- الدالة اللي بيستخدمها `functions/media-read-url` في وضع الدفعة.
--
-- كانت **لايف بس** ومش موجودة في الريبو خالص: أي بناء من الفرع كان بيرجّع
-- media-read-url للمسار القديم (نداء لكل مسار) بهدوء — الأداء بينزل من غير
-- أي خطأ يبان. النص تحت منسوخ حرفيًا من القاعدة (pg_get_functiondef) يوم ٢٠٢٧-٠١-٠١.
--
-- ⚠️ محتاجة تتسجل في schema_migrations زي أي patch تاني.
--
-- الصلاحيات الحالية على القاعدة: service_role بس (anon/authenticated مسحوبين)،
-- لأن الدالة بتاخد p_uid صريح وبتتندى من الـedge function بـservice_role.

CREATE OR REPLACE FUNCTION public.media_read_batch(p_uid uuid, p_paths text[]) RETURNS TABLE(path text, slot integer, allowed boolean, supported boolean, readable boolean) LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $function$ with wanted as ( select distinct trim(p) as path from unnest(coalesce(p_paths, array[]::text[])) as p where p is not null and length(trim(p)) > 0 ), gate as ( select coalesce(public.is_allowed(p_uid), false) as allowed ), parts as ( select w.path, split_part(w.path, '/', 1) as kind, split_part(w.path, '/', 2) as a, split_part(w.path, '/', 3) as b, split_part(w.path, '/', 4) as c, array_length(string_to_array(w.path, '/'), 1) as depth from wanted w ), shaped as ( select p.path, p.kind, p.a, p.b, p.c, case when p.kind = 'chat' and p.depth = 4 and p.a <> '' and p.b <> '' and p.c <> '' and p.a ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then p.a::uuid end as chat_uuid, (p.kind = 'chat' and p.depth = 4 and p.a <> '' and p.b <> '' and p.c <> '') or (p.kind = 'avatar' and p.depth = 3 and p.a <> '' and p.b <> '') as supported from parts p ) select s.path, (select public.media_slot_for(s.path))::integer as slot, g.allowed, s.supported, case when not s.supported then null when s.kind = 'avatar' then true else ( exists ( select 1 from public.chat_members cm where cm.chat_id = s.chat_uuid and cm.user_id = p_uid ) or exists ( select 1 from public.messages m join public.chat_members cm2 on cm2.chat_id = m.chat_id where (m.metadata->>'path' = s.path or m.metadata->>'thumb' = s.path) and m.deleted_at is null and (m.expires_at is null or m.expires_at > now()) and cm2.user_id = p_uid ) ) end as readable from shaped s cross join gate g; $function$;

revoke all on function public.media_read_batch(uuid, text[]) from public, anon, authenticated;
grant execute on function public.media_read_batch(uuid, text[]) to service_role;

comment on function public.media_read_batch(uuid, text[]) is
  'batch media read: slot + allowed + supported + readable لكل مسار في نداء واحد. service_role فقط.';

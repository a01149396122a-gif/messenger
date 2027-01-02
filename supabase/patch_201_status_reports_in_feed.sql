-- ============================================================
-- patch_201_status_reports_in_feed.REGENERATED.sql
-- ============================================================
-- مولَّد من الجسم الحيّ لـ`public.admin_reports_feed` (pg_get_functiondef)
-- بعد إضافة بلاغات الحالة. التاريخ: 2027-01-01.
--
-- ليه اتعمل: الملف الأصلي `patch_201_status_reports_in_feed.sql` بيرجّع
-- ١٢ عمود، والنسخة الحيّة بترجّع ٢٣. تنفيذ الملف الأصلي على قاعدة فيها
-- النسخة الحيّة كان بيشيل ١١ عمود بيستخدمهم الـconsole:
--   message_type · media_path · media_bucket · media_mime · media_thumb_path ·
--   media_duration_ms · is_sticker · media_state · media_caption ·
--   target_name · target_avatar_path
--
-- الفرق عن الجسم الحيّ قبل الباتش: فرع union لـ`status_reports`، وعمود
-- `status_text` في الـCTE، و٣ فروع `when 'status'` (target_preview /
-- target_name / target_avatar_path)، ونقل `limit v_limit` لآخر الـselect
-- عشان السقف يبقى على الاتحاد مش على كل فرع لوحده.
--
-- آمن على قاعدة فيها النسخة الحيّة: نفس التوقيع، نفس الـACL، نفس الجسم.
-- ============================================================

begin;

CREATE OR REPLACE FUNCTION public.admin_reports_feed(p_kind text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_limit integer DEFAULT 100)
 RETURNS TABLE(id uuid, target_kind text, target_id uuid, chat_id uuid, reason text, created_at timestamp with time zone, status text, reviewed_at timestamp with time zone, reporter_id uuid, reporter_name text, target_user_id uuid, target_preview text, message_type text, media_path text, media_bucket text, media_mime text, media_thumb_path text, media_duration_ms integer, is_sticker boolean, media_state text, media_caption text, target_name text, target_avatar_path text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 100), 1), 200);
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق المراجعة';
  end if;

  return query
  with base as (
    select
      r.id,
      r.target_kind,
      r.target_id,
      r.chat_id,
      r.reason,
      r.created_at,
      r.status,
      r.reviewed_at,
      r.reporter_id,
      coalesce(nullif(trim(rp.display_name), ''), rp.username, 'مستخدم') as reporter_name,
      m.id           as message_id,
      m.sender_id    as message_sender_id,
      m.type         as message_type,
      m.deleted_at   as message_deleted_at,
      m.content      as message_content,
      m.metadata     as message_metadata,
      coalesce(
        nullif(trim(m.metadata ->> 'path'), ''),
        case
          when trim(m.content) ~ '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$'
          then trim(m.content)
        end
      ) as media_path,
      p.display_name as target_display,
      p.username     as target_username,
      p.avatar_url   as target_avatar,
      c.title        as chat_title,
      c.photo_url    as chat_photo,
      c.created_by   as chat_owner,
      (
        select coalesce(nullif(trim(p2.display_name), ''), p2.username)
          from public.chat_members m2
          join public.profiles p2 on p2.id = m2.user_id
         where m2.chat_id = c.id
           and m2.user_id <> c.created_by
         limit 1
      ) as chat_peer_name,
      sp.display_name as sender_display,
      sp.username     as sender_username,
      sp.avatar_url   as sender_avatar,
      null::text      as status_text
    from public.content_reports r
    left join public.profiles rp on rp.id = r.reporter_id
    left join public.messages m  on r.target_kind = 'message' and m.id = r.target_id
    left join public.profiles sp on sp.id = m.sender_id
    left join public.profiles p  on r.target_kind = 'user' and p.id = r.target_id
    left join public.chats c     on r.target_kind = 'chat' and c.id = r.target_id
   where (p_kind is null or r.target_kind = p_kind)
     and (p_status is null or r.status = p_status)

    union all

    -- بلاغات الحالة: مفيش chat_id ولا message. `chat_owner` هنا بيشيل
    -- مالك الحالة عشان يطلع في target_user_id من الـselect النهائي.
    select
      sr.id,
      'status'::text,
      sr.status_id,
      null::uuid,
      sr.reason,
      sr.created_at,
      'open'::text,
      null::timestamptz,
      sr.reporter_id,
      coalesce(nullif(trim(srp.display_name), ''), srp.username, 'مستخدم'),
      null::uuid,
      null::uuid,
      null::text,
      null::timestamptz,
      null::text,
      null::jsonb,
      null::text,
      sop.display_name,
      sop.username,
      sop.avatar_url,
      null::text,
      null::text,
      sr.owner_id,
      null::text,
      null::text,
      null::text,
      null::text,
      left(
        coalesce(
          nullif(trim(s.text_content), ''),
          nullif(trim(s.caption), ''),
          case s.kind when 'video' then 'فيديو' when 'image' then 'صورة' else 'حالة نصية' end
        ), 160)
    from public.status_reports sr
    left join public.profiles srp on srp.id = sr.reporter_id
    left join public.profiles sop on sop.id = sr.owner_id
    left join public.statuses s   on s.id  = sr.status_id
   where (p_kind is null or 'status' = p_kind)
     and (p_status is null or 'open' = p_status)
  )
  select
    b.id,
    b.target_kind,
    b.target_id,
    b.chat_id,
    b.reason,
    b.created_at,
    b.status,
    b.reviewed_at,
    b.reporter_id,
    b.reporter_name,
    case b.target_kind
      when 'message' then b.message_sender_id
      when 'user'    then b.target_id
      else b.chat_owner
    end,
    case b.target_kind
      when 'message' then left(coalesce(b.message_content, ''), 160)
      when 'user'    then coalesce(nullif(trim(b.target_display), ''), b.target_username)
      when 'status'  then left(coalesce(b.status_text, ''), 160)
      else coalesce(nullif(trim(b.chat_title), ''), b.chat_peer_name)
    end,
    b.message_type,
    b.media_path,
    case
      when b.message_id is null then null
      when b.message_type = 'sticker' then 'stickers'
      else 'chat-media'
    end,
    b.message_metadata ->> 'mime',
    b.message_metadata ->> 'thumb',
    case
      when coalesce(b.message_metadata ->> 'duration_ms', '') ~ '^[0-9]+$'
        then (b.message_metadata ->> 'duration_ms')::integer
      when coalesce(b.message_metadata ->> 'duration', '') ~ '^[0-9]+(\.[0-9]+)?$'
        then round((b.message_metadata ->> 'duration')::numeric * 1000)::integer
      else null
    end,
    coalesce(b.message_type = 'sticker', false),
    case
      when b.target_kind <> 'message' then null
      when b.message_id is null then 'missing'
      when b.message_deleted_at is not null then 'deleted'
      when (b.message_metadata ->> 'media_expired') = 'true' then 'expired'
      when b.message_type <> 'text' and b.media_path is null then 'missing'
      else 'ok'
    end,
    case
      when b.message_content is null then null
      when trim(b.message_content) ~ '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$' then null
      else b.message_content
    end,
    case b.target_kind
      when 'message' then coalesce(nullif(trim(b.sender_display), ''), b.sender_username)
      when 'user'    then coalesce(nullif(trim(b.target_display), ''), b.target_username)
      when 'status'  then coalesce(nullif(trim(b.target_display), ''), b.target_username)
      else coalesce(nullif(trim(b.chat_title), ''), b.chat_peer_name)
    end,
    case b.target_kind
      when 'message' then b.sender_avatar
      when 'user'    then b.target_avatar
      when 'status'  then b.target_avatar
      else b.chat_photo
    end
  from base b
  order by b.created_at desc
  limit v_limit;
end;
$function$;

revoke all on function public.admin_reports_feed(text, text, integer) from public, anon;
grant execute on function public.admin_reports_feed(text, text, integer) to authenticated;

commit;

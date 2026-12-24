-- ============================================================
--  patch_139 — البلاغ بيعرض المحتوى الحقيقي (صورة/فيديو/صوت/ملصق)
-- ============================================================
-- المشكلة: `admin_reports_feed` (patch_136) بترجّع `target_preview` =
-- `messages.content` بس. الرسالة اللي نوعها صورة/فيديو/صوت/ملصق محتواها
-- في `metadata.path` مش في `content`، فالمعاينة بتطلع فاضية والمراجع
-- بيشوف بلاغ من غير ما يشوف المحتوى اللي بيتحاكم عليه.
--
-- الحل: نفس الدالة (نفس الاسم ونفس المعاملات) بترجّع كمان:
--   * نوع الرسالة + مسار الميديا + الباكت (chat-media / stickers)
--   * الـmime + مسار المصغّرة + مدة الصوت/الفيديو
--   * الكابشن كامل (مش ١٦٠ حرف)
--   * حالة المحتوى: ok / deleted / expired / missing — عشان الشاشة تقول
--     «المحتوى مش متاح» بصراحة بدل ما تعرض مربع فاضي
--   * اسم وصورة الجهة المبلَّغ عنها (شخص/مجموعة)
--
-- كل ده جوه السيرفر بنفس `security definer` ونفس حارس `is_app_staff()`:
-- التطبيق لسه مش بيقرا `messages` ولا `profiles` بنفسه.
--
-- ملاحظة نشر: لو الباتش ده ماتطبّقش، الشاشة بتشتغل بالقديم (نص بس) من غير
-- كراش — الحقول الزيادة بترجع null والعميل بيتعامل معاها كـ«مفيش ميديا».
-- الرجوع: patch_139_report_media_ROLLBACK.sql
-- ============================================================

begin;

-- لازم drop قبل create: الـreturns table اتغيّر، وPostgres مابيسمحش
-- بتغيير نوع الإرجاع بـcreate or replace.
drop function if exists public.admin_reports_feed(text, text, integer);

create or replace function public.admin_reports_feed(
  p_kind   text default null,
  p_status text default null,
  p_limit  integer default 100
)
returns table (
  id                 uuid,
  target_kind        text,
  target_id          uuid,
  chat_id            uuid,
  reason             text,
  created_at         timestamptz,
  status             text,
  reviewed_at        timestamptz,
  reporter_id        uuid,
  reporter_name      text,
  target_user_id     uuid,
  target_preview     text,
  message_type       text,
  media_path         text,
  media_bucket       text,
  media_mime         text,
  media_thumb_path   text,
  media_duration_ms  integer,
  is_sticker         boolean,
  media_state        text,
  media_caption      text,
  target_name        text,
  target_avatar_path text
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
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
      -- مسار الميديا: `metadata.path` (الشكل الحالي)، وإلا `content` لو
      -- شكله مسار تخزين فعلاً (رسايل قديمة). نفس قاعدة العميل في
      -- `VideoMedia.looksLikeStoragePath`: مقاطع مفصولة بـ`/` من محارف
      -- آمنة، من غير مسافات ولا `:` ولا `..`.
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
      -- المحادثة الفردية عنوانها فاضي: بنعرض اسم الطرف التاني بدل «مجموعة»
      -- من غير اسم.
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
      sp.avatar_url   as sender_avatar
    from public.content_reports r
    left join public.profiles rp on rp.id = r.reporter_id
    left join public.messages m  on r.target_kind = 'message' and m.id = r.target_id
    left join public.profiles sp on sp.id = m.sender_id
    left join public.profiles p  on r.target_kind = 'user' and p.id = r.target_id
    left join public.chats c     on r.target_kind = 'chat' and c.id = r.target_id
   where (p_kind is null or r.target_kind = p_kind)
     and (p_status is null or r.status = p_status)
   order by r.created_at desc
   limit v_limit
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
    -- اللي هيتحظر: صاحب الرسالة، أو الشخص المبلَّغ عنه، أو مالك المجموعة
    case b.target_kind
      when 'message' then b.message_sender_id
      when 'user'    then b.target_id
      else b.chat_owner
    end,
    -- معاينة المحتوى: نص الرسالة/الكابشن، أو اسم الشخص، أو اسم المجموعة
    case b.target_kind
      when 'message' then left(coalesce(b.message_content, ''), 160)
      when 'user'    then coalesce(nullif(trim(b.target_display), ''), b.target_username)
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
    -- المدة: `duration_ms` الحالي، وإلا `duration` بالثواني للرسايل القديمة.
    case
      when coalesce(b.message_metadata ->> 'duration_ms', '') ~ '^[0-9]+$'
        then (b.message_metadata ->> 'duration_ms')::integer
      when coalesce(b.message_metadata ->> 'duration', '') ~ '^[0-9]+(\.[0-9]+)?$'
        then round((b.message_metadata ->> 'duration')::numeric * 1000)::integer
      else null
    end,
    coalesce(b.message_type = 'sticker', false),
    -- حالة المحتوى: هل اللي في البلاغ لسه موجود؟
    case
      when b.target_kind <> 'message' then null
      when b.message_id is null then 'missing'
      when b.message_deleted_at is not null then 'deleted'
      when (b.message_metadata ->> 'media_expired') = 'true' then 'expired'
      when b.message_type <> 'text' and b.media_path is null then 'missing'
      else 'ok'
    end,
    -- الكابشن كامل (مش مقطوع على ١٦٠ زي target_preview)
    case
      when b.message_content is null then null
      when trim(b.message_content) ~ '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$' then null
      else b.message_content
    end,
    case b.target_kind
      when 'message' then coalesce(nullif(trim(b.sender_display), ''), b.sender_username)
      when 'user'    then coalesce(nullif(trim(b.target_display), ''), b.target_username)
      else coalesce(nullif(trim(b.chat_title), ''), b.chat_peer_name)
    end,
    case b.target_kind
      when 'message' then b.sender_avatar
      when 'user'    then b.target_avatar
      else b.chat_photo
    end
  from base b
  order by b.created_at desc;
end;
$$;

revoke all on function public.admin_reports_feed(text, text, integer) from public, anon;
grant execute on function public.admin_reports_feed(text, text, integer) to authenticated;

commit;

-- التحقق بعد التطبيق:
--   -- بلاغ عن صورة: لازم media_path و media_bucket و media_state = 'ok'
--   select target_kind, message_type, media_path, media_bucket, media_state
--     from public.admin_reports_feed(null, null, 5);
--   -- بلاغ عن رسالة اتحذفت: media_state = 'deleted'

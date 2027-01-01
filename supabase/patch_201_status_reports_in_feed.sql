-- ⛔⛔ لا تنفّذ الملف ده — نسخة خاطئة، مستبدلة. ⛔⛔
-- ============================================================
-- السبب: الدالة الحيّة `admin_reports_feed` بترجّع ٢٣ عمود (العميل
-- بيستخدم `message_type` · `media_path` · `media_bucket` · `media_mime`
-- · `media_thumb_path` · `media_duration_ms` · `is_sticker` · `media_state`
-- · `media_caption` · `target_name` · `target_avatar_path`)، والنسخة اللي
-- تحت بترجّع ١٢ بس — تنفيذها على بيئة تانية بيشيل ١١ عمود من الواجهة.
-- الاتنين اتقارنوا على الحيّ، واتنفّذت نسخة مولّدة من الجسم الحيّ جوه
-- rollback. الملف الصح بيتوصل من المشغّل باسم
-- `patch_201_status_reports_in_feed.REGENERATED.sql` وهيلغي الملف ده.
--
-- قاعدة: `create or replace` لدالة موجودة — الحيّ هو مصدر الحقيقة،
-- مش الملف اللي في الريبو. قارن قبل التنفيذ.
-- ============================================================

-- ============================================================
-- patch_201 — بند ٢٢: بلاغات الحالة تظهر في قايمة مراجعة البلاغات
-- ============================================================
-- المشكلة: زرار «إبلاغ» على الحالة بيكتب في `status_reports`
-- (`supabase_status_repository.dart:reportStatus`)، والجدول ده إدخال بس —
-- `revoke all ... from anon, authenticated` + `grant insert` (patch_037).
-- يعني **مفيش أي حد بيقرأ البلاغات دي**: لا المستخدم، ولا فريق المراجعة.
-- بلاغات المحتوى التانية (رسالة/شخص/مجموعة) بتظهر في `admin_reports_feed`
-- (patch_136)، فالحالة كانت البند الوحيد اللي بيتبلّغ عنه ويضيع.
--
-- الحل: نفس القايمة `admin_reports_feed` بقت تجمع الاتنين — بلاغات
-- `content_reports` زي ما هي + بلاغات `status_reports` بـ`target_kind='status'`.
-- مفيش تغيير في الجداول ولا في العميل: البلاغ بيتكتب مكانه، والفرق إن
-- بقى فيه حد بيقراه.
--
-- ملاحظات:
--  • `status_reports` مفيهاش عمود حالة/مراجعة، فالصفوف دي بتطلع بـ
--    `status='open'` و`reviewed_at = null`. تغيير حالتها محتاج عمودين
--    جداد (`status`, `reviewed_at`) — مش في الباتش ده، عشان يفضل صغير
--    وقابل للتراجع.
--  • الحالة بتنتهي بعد ٢٤ ساعة و`status_reports` عليها
--    `on delete cascade` من `statuses`، فالبلاغ بيختفي مع الحالة. القايمة
--    بتعرض `target_preview` محفوظ في الصف وقت القراءة (نص/كابشن)، مش
--    مضمون يفضل بعد الحذف.
-- ============================================================

begin;

create or replace function public.admin_reports_feed(
  p_kind   text default null,
  p_status text default null,
  p_limit  integer default 100
)
returns table (
  id             uuid,
  target_kind    text,
  target_id      uuid,
  chat_id        uuid,
  reason         text,
  created_at     timestamptz,
  status         text,
  reviewed_at    timestamptz,
  reporter_id    uuid,
  reporter_name  text,
  target_user_id uuid,
  target_preview text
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
  with feed as (
    select r.id,
           r.target_kind,
           r.target_id,
           r.chat_id,
           r.reason,
           r.created_at,
           r.status,
           r.reviewed_at,
           r.reporter_id,
           coalesce(nullif(trim(rp.display_name), ''), rp.username, 'مستخدم') as reporter_name,
           -- اللي هيتحظر: صاحب الرسالة، أو الشخص المبلَّغ عنه، أو مالك المجموعة
           case r.target_kind
             when 'message' then (select m.sender_id from public.messages m where m.id = r.target_id)
             when 'user'    then r.target_id
             else (select c.created_by from public.chats c where c.id = r.target_id)
           end as target_user_id,
           -- معاينة المحتوى: نص الرسالة، أو اسم الشخص، أو اسم المجموعة
           case r.target_kind
             when 'message' then (
               select left(coalesce(m.content, ''), 160)
                 from public.messages m where m.id = r.target_id
             )
             when 'user' then (
               select coalesce(nullif(trim(p.display_name), ''), p.username)
                 from public.profiles p where p.id = r.target_id
             )
             else (
               select c.title from public.chats c where c.id = r.target_id
             )
           end as target_preview
      from public.content_reports r
      left join public.profiles rp on rp.id = r.reporter_id

    union all

    -- بلاغات الحالة: مفيش `chat_id` (الحالة مش جوه محادثة)، والهدف
    -- صاحب الحالة نفسه.
    select sr.id,
           'status'::text,
           sr.status_id,
           null::uuid,
           sr.reason,
           sr.created_at,
           'open'::text,
           null::timestamptz,
           sr.reporter_id,
           coalesce(nullif(trim(srp.display_name), ''), srp.username, 'مستخدم'),
           sr.owner_id,
           (
             select left(
                      coalesce(nullif(trim(s.text_content), ''),
                               nullif(trim(s.caption), ''),
                               case s.kind when 'video' then 'فيديو' when 'image' then 'صورة' else 'حالة نصية' end),
                      160)
               from public.statuses s where s.id = sr.status_id
           )
      from public.status_reports sr
      left join public.profiles srp on srp.id = sr.reporter_id
  )
  select f.id,
         f.target_kind,
         f.target_id,
         f.chat_id,
         f.reason,
         f.created_at,
         f.status,
         f.reviewed_at,
         f.reporter_id,
         f.reporter_name,
         f.target_user_id,
         f.target_preview
    from feed f
   where (p_kind is null or f.target_kind = p_kind)
     and (p_status is null or f.status = p_status)
   order by f.created_at desc
   limit v_limit;
end;
$$;

revoke all on function public.admin_reports_feed(text, text, integer) from public, anon;
grant execute on function public.admin_reports_feed(text, text, integer) to authenticated;

commit;

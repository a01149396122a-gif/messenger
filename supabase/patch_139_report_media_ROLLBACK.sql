-- ============================================================
--  patch_139_report_media_ROLLBACK — رجوع مراجعة البلاغات للنص بس
-- ============================================================
-- بيرجّع `admin_reports_feed` لنسخة patch_136 (بدون حقول الميديا).
-- الشاشة هتشتغل بالقديم: نص الرسالة/اسم الجهة بس.
-- ============================================================

begin;

drop function if exists public.admin_reports_feed(text, text, integer);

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
  select r.id,
         r.target_kind,
         r.target_id,
         r.chat_id,
         r.reason,
         r.created_at,
         r.status,
         r.reviewed_at,
         r.reporter_id,
         coalesce(nullif(trim(rp.display_name), ''), rp.username, 'مستخدم'),
         -- اللي هيتحظر: صاحب الرسالة، أو الشخص المبلَّغ عنه، أو مالك المجموعة
         case r.target_kind
           when 'message' then (select m.sender_id from public.messages m where m.id = r.target_id)
           when 'user'    then r.target_id
           else (select c.created_by from public.chats c where c.id = r.target_id)
         end,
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
         end
    from public.content_reports r
    left join public.profiles rp on rp.id = r.reporter_id
   where (p_kind is null or r.target_kind = p_kind)
     and (p_status is null or r.status = p_status)
   order by r.created_at desc
   limit v_limit;
end;
$$;

revoke all on function public.admin_reports_feed(text, text, integer) from public, anon;
grant execute on function public.admin_reports_feed(text, text, integer) to authenticated;

revoke all on function public.admin_reports_feed(text, text, integer) from public, anon;
grant execute on function public.admin_reports_feed(text, text, integer) to authenticated;

commit;

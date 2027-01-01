-- ============================================================
--  patch_136 — مراجعة البلاغات (شاشة المالك)
-- ============================================================
-- المشكلة: شاشة الإبلاغ بتوعد المستخدم إن «البلاغ هيوصل لفريق المراجعة»،
-- والبلاغات بتتكتب في `content_reports` ومحدش بيقراها: الجدول إدخال بس
-- للمستخدم، والقراءة كانت من لوحة السوبابيز بالـservice_role.
--
-- الحل:
--   ١. حالة على صف البلاغ: status / reviewed_by / reviewed_at.
--   ٢. قراءة وتحديث للأدمن بس، عن طريق `is_app_staff()` (patch_128) —
--      المستخدم العادي يفضل **إدخال فقط** زي ما هو.
--   ٣. RPC واحد `admin_reports_feed()` بيرجّع البلاغ + اسم المُبلِّغ +
--      معاينة المحتوى المبلَّغ عنه + صاحب المحتوى (اللي هيتحظر) — كل ده
--      جوه السيرفر، فالتطبيق مش محتاج يقرا جداول مش بتاعته.
--   ٤. RPC `admin_set_report_status()` بتكتب الحالة والمراجع والوقت.
--
-- ملاحظة نشر: مش لازم المستخدم يطبّقه دلوقتي — الشاشة بتشتغل من غير
-- الجدول/الدوال وبتقول «المراجعة مش مفعّلة على السيرفر» بدل ما تقع.
-- الرجوع: patch_136_report_review_ROLLBACK.sql
-- ============================================================

begin;

-- ===== ١) الحالة على الصف =====
alter table public.content_reports
  add column if not exists status text not null default 'new',
  add column if not exists reviewed_by uuid references auth.users (id) on delete set null,
  add column if not exists reviewed_at timestamptz;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'content_reports_status_check'
  ) then
    alter table public.content_reports
      add constraint content_reports_status_check
      check (status in ('new', 'blocked', 'dismissed'));
  end if;
end $$;

create index if not exists content_reports_status_idx
  on public.content_reports (status, created_at desc);

-- ===== ٢) صلاحيات: قراءة وتحديث للأدمن بس =====
-- الإدخال للمستخدم زي ما هو (patch_131). بنزوّد select/update بس،
-- والـRLS هي اللي بتحكم مين فيهم.
grant select, update on public.content_reports to authenticated;

drop policy if exists content_reports_staff_read on public.content_reports;
create policy content_reports_staff_read on public.content_reports
  for select to authenticated
  using (public.is_app_staff());

drop policy if exists content_reports_staff_update on public.content_reports;
create policy content_reports_staff_update on public.content_reports
  for update to authenticated
  using (public.is_app_staff())
  with check (public.is_app_staff());

-- ===== ٣) قايمة المراجعة =====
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

-- ===== ٤) تغيير حالة البلاغ =====
create or replace function public.admin_set_report_status(
  p_report uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق المراجعة';
  end if;
  if p_status not in ('new', 'blocked', 'dismissed') then
    raise exception 'حالة غير معروفة';
  end if;

  update public.content_reports
     set status      = p_status,
         reviewed_by = (select auth.uid()),
         reviewed_at = now()
   where id = p_report;

  if not found then
    raise exception 'البلاغ مش موجود';
  end if;
end;
$$;

revoke all on function public.admin_set_report_status(uuid, text) from public, anon;
grant execute on function public.admin_set_report_status(uuid, text) to authenticated;

commit;

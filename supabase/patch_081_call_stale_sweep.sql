-- ============================================================
--  patch_081_call_stale_sweep.sql
--
--  مشكلة: لو المتصفح/التاب اتقفل والمكالمة شغالة، الصف بيفضل
--  status='accepted' و ended_at=null للأبد، وده بيمنع أي مكالمة جديدة
--  («مشغول»).
--
--  الحل من ناحيتين:
--   1) نبضة من الكلاينت: كل 20 ثانية وهو متصل بيعمل update على الصف،
--      فـ updated_at بيتحرك. لو التاب اتقفل النبض بيقف.
--   2) كنس على السيرفر: أي صف ringing/accepted عدّى 90 ثانية من غير
--      نبضة بيتقفل stale.
--
--  آمن يتشغّل أكتر من مرة.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 1) عمود updated_at + تريجر بيحرّكه مع أي update
-- ------------------------------------------------------------
alter table public.call_sessions
  add column if not exists updated_at timestamptz not null default now();

-- الصفوف القديمة بتاخد وقتها الحقيقي بدل now() (وإلا الكنس هيسيبها مفتوحة
-- دقيقة كمان).
update public.call_sessions
   set updated_at = coalesce(ended_at, answered_at, started_at);

create or replace function public.tg_call_session_touch()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists call_sessions_touch on public.call_sessions;
create trigger call_sessions_touch
  before update on public.call_sessions
  for each row execute function public.tg_call_session_touch();

create index if not exists call_sessions_stale_idx
  on public.call_sessions (updated_at)
  where status in ('ringing', 'accepted');

-- ------------------------------------------------------------
-- 2) الكنس
--
--    ringing  → missed / no_answer   (الرنين خلص ومحدش رد)
--    accepted → ended  / stale       (كانت متصلة والطرف اللي كان فيها
--                                     اختفى)
--
--    duration_seconds بتتحسب من answered_at.
--    ended_by بيفضل null لأن العمود uuid مربوط بـauth.users، ومفيش
--    مستخدم اسمه 'system'؛ اللي بيفرّق الحالة دي هو end_reason='stale'.
-- ------------------------------------------------------------
create or replace function public.sweep_stale_call_sessions()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer;
begin
  with closed as (
    update public.call_sessions
       set status = case when status = 'ringing' then 'missed' else 'ended' end,
           ended_at = now(),
           ended_by = null,
           end_reason = case when status = 'ringing' then 'no_answer' else 'stale' end,
           duration_seconds = case
             when answered_at is null then null
             else greatest(0, extract(epoch from (now() - answered_at))::int)
           end
     where status in ('ringing', 'accepted')
       and updated_at < now() - interval '90 seconds'
    returning 1
  )
  select count(*) into v_count from closed;
  return v_count;
end;
$$;

revoke execute on function public.sweep_stale_call_sessions() from public, anon, authenticated;

-- ------------------------------------------------------------
-- 3) الجدولة: كل دقيقة لو pg_cron موجود
--    (لو مش موجود، الدالة موجودة وينفع تتنادى من أي job موجود زي jobid 13)
-- ------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    begin
      perform cron.unschedule('call_sessions_stale_sweep');
    exception when others then null;
    end;
    perform cron.schedule(
      'call_sessions_stale_sweep',
      '* * * * *',
      'select public.sweep_stale_call_sessions();'
    );
    raise notice 'cron job call_sessions_stale_sweep scheduled every minute';
  else
    raise notice 'pg_cron not installed: call public.sweep_stale_call_sessions() from your existing job';
  end if;
end $$;

commit;

-- تحقق بعد التشغيل:
--   select public.sweep_stale_call_sessions();                       -- بيرجع عدد الصفوف اللي اتقفلت
--   select id, status, end_reason, ended_by, duration_seconds, updated_at
--     from public.call_sessions where status in ('ringing','accepted') order by updated_at;

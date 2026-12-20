-- patch_037_statuses.sql
-- الحالات (ستوري ٢٤ ساعة).
--
-- الشكل:
--   * public.statuses      صف لكل حالة: نص بخلفية لونية، أو صورة مع تعليق،
--                          أو فيديو (media_path + media_type + duration_ms).
--                          expires_at بيتحسب في الداتابيز (24 ساعة) ومش بيتعدل.
--   * public.status_views  مين شاف حالة إيه وامتى. المفتاح الأساسي (status_id, viewer_id)
--                          معناه إن المشاهدة تتسجل مرة واحدة، ومفيش سياسة تحديث ولا حذف:
--                          الصف بيتكتب مرة وخلاص.
--
-- مين يشوف إيه:
--   صاحب الحالة، أو أي مستخدم مسموح (is_allowed) بينه وبين صاحبها محادثة مشتركة
--   (فردية أو جروب)، وبشرط إن مفيش حظر في الاتجاهين، وإن الحالة لسه ما انتهتش.
--   الدالة can_see_status هي المصدر الوحيد للقرار ده، وكل السياسات بتستشيرها.
--
-- الملفات: نفس باكت الميديا (chat-media) ونفس مسار الرفع <chat_id>/<uid>/<file>،
--   والفرق الوحيد إن أول مجلد اسمه الحرفي 'status' بدل chat_id. كده تحويل التخزين
--   لـ B2 بعدين بيمشي على نفس المسار من غير أي تغيير في العميل.
--
-- التنظيف: cleanup_expired_statuses بتمسح الصفوف المنتهية وملفاتها. بتتنادى من التطبيق
--   مرة كل ساعة، وبتتسجل كـ pg_cron كل ساعة لو الإضافة متاحة على الخطة.

begin;

-- ------------------------------------------------------------
-- 1) الجداول
-- ------------------------------------------------------------

create table if not exists public.statuses (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users (id) on delete cascade,
  kind             text not null check (kind in ('text', 'image', 'video')),
  text_content     text,
  caption          text,
  -- لون الخلفية للحالة النصية كقيمة ARGB (0xAARRGGBB) — نفس شكل Color.value في فلاتر.
  -- bigint مش integer: العميل بيبعت 0xFFRRGGBB وده أكبر من حد int4 (22003).
  background_color bigint,
  media_path       text,
  -- نوع الميديا الخشن ('image' أو 'video') — مش mime. ده اللي العميل بيبعته
  -- وقت النشر، ومعاه مدة الفيديو بالملي ثانية (0..60000).
  media_type       text,
  duration_ms      integer,
  media_width      integer,
  media_height     integer,
  created_at       timestamptz not null default now(),
  expires_at       timestamptz not null default now() + interval '24 hours',
  constraint statuses_payload check (
    (
      kind = 'text'
      and text_content is not null
      and char_length(text_content) between 1 and 700
      and media_path is null
      and background_color is not null
    )
    or (
      kind in ('image', 'video')
      and media_path is not null
      and char_length(media_path) between 1 and 300
      and text_content is null
    )
  ),
  constraint statuses_media_type_check check (
    media_type is null or media_type in ('image', 'video')
  ),
  constraint statuses_duration_check check (
    duration_ms is null or duration_ms between 0 and 60000
  ),
  constraint statuses_caption_len check (caption is null or char_length(caption) <= 300),
  -- مدة الحياة ثابتة: ٢٤ ساعة، وبسقف ٢٥ ساعة للسماح بفروق ثواني بين now() بتاع
  -- الإدخال و now() بتاع القيد.
  constraint statuses_ttl check (
    expires_at > created_at and expires_at <= created_at + interval '25 hours'
  )
);

create index if not exists statuses_user_created_idx on public.statuses (user_id, created_at desc);
create index if not exists statuses_expires_idx on public.statuses (expires_at);
-- قراءة الملف بيدوّر على الحالة بمسارها (سياسة التخزين تحت)، فالمسار لازم يكون مفهرس وفريد.
create unique index if not exists statuses_media_path_idx
  on public.statuses (media_path) where media_path is not null;

-- ترقية لأي داتابيز طبّقت نسخة قديمة من الملف ده (بدون فيديو): نفس النتيجة
-- بالظبط زي الإنشاء من الأول، والملف بيتعاد بأمان.
alter table public.statuses add column if not exists media_type  text;
alter table public.statuses add column if not exists duration_ms integer;

alter table public.statuses drop constraint if exists statuses_kind_check;
alter table public.statuses add constraint statuses_kind_check
  check (kind in ('text', 'image', 'video'));

alter table public.statuses drop constraint if exists statuses_payload;
alter table public.statuses add constraint statuses_payload check (
  (
    kind = 'text'
    and text_content is not null
    and char_length(text_content) between 1 and 700
    and media_path is null
    and background_color is not null
  )
  or (
    kind in ('image', 'video')
    and media_path is not null
    and char_length(media_path) between 1 and 300
    and text_content is null
  )
);

alter table public.statuses drop constraint if exists statuses_media_type_check;
alter table public.statuses add constraint statuses_media_type_check
  check (media_type is null or media_type in ('image', 'video'));

alter table public.statuses drop constraint if exists statuses_duration_check;
alter table public.statuses add constraint statuses_duration_check
  check (duration_ms is null or duration_ms between 0 and 60000);

create table if not exists public.status_views (
  status_id uuid not null references public.statuses (id) on delete cascade,
  viewer_id uuid not null references auth.users (id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (status_id, viewer_id)
);

create index if not exists status_views_viewer_idx on public.status_views (viewer_id, status_id);

-- ------------------------------------------------------------
-- 2) مين يقدر يشوف حالة مين
-- ------------------------------------------------------------

create or replace function public.can_see_status(p_author uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select
    p_author = (select auth.uid())
    or (
      p_author is not null
      and public.is_allowed((select auth.uid()))
      and exists (
        select 1
          from public.chat_members me
          join public.chat_members them on them.chat_id = me.chat_id
         where me.user_id = (select auth.uid())
           and them.user_id = p_author
      )
      and not exists (
        select 1
          from public.blocked_users b
         where (b.blocker_id = (select auth.uid()) and b.blocked_id = p_author)
            or (b.blocker_id = p_author and b.blocked_id = (select auth.uid()))
      )
    );
$$;

revoke execute on function public.can_see_status(uuid) from public, anon;
grant execute on function public.can_see_status(uuid) to authenticated;

-- ------------------------------------------------------------
-- 3) الصلاحيات (RLS)
-- ------------------------------------------------------------

alter table public.statuses     enable row level security;
alter table public.status_views enable row level security;

revoke all on public.statuses, public.status_views from anon, authenticated;
grant select, insert, delete on public.statuses     to authenticated;
grant select, insert         on public.status_views to authenticated;

-- صاحبها يشوفها دايماً (حتى بعد الانتهاء، عشان يقدر يمسحها)، وغير كده لازم
-- تكون لسه شغالة ومربوط معاه بمحادثة.
drop policy if exists statuses_select_visible on public.statuses;
create policy statuses_select_visible on public.statuses
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or (expires_at > now() and public.can_see_status(user_id))
  );

drop policy if exists statuses_insert_own on public.statuses;
create policy statuses_insert_own on public.statuses
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and public.is_allowed((select auth.uid()))
  );

drop policy if exists statuses_delete_own on public.statuses;
create policy statuses_delete_own on public.statuses
  for delete to authenticated
  using (user_id = (select auth.uid()));

-- المشاهدة: لنفسي، على حالة حد تاني، لسه شغالة، ومربوطين. والتسجيل مرة واحدة
-- لأن المفتاح الأساسي (status_id, viewer_id) بيمنع التكرار.
drop policy if exists status_views_insert_visible on public.status_views;
create policy status_views_insert_visible on public.status_views
  for insert to authenticated
  with check (
    viewer_id = (select auth.uid())
    and exists (
      select 1
        from public.statuses s
       where s.id = status_views.status_id
         and s.user_id <> (select auth.uid())
         and s.expires_at > now()
         and public.can_see_status(s.user_id)
    )
  );

-- أنا أشوف مشاهداتي، وصاحب الحالة يشوف مين شافها.
drop policy if exists status_views_select_own_or_author on public.status_views;
create policy status_views_select_own_or_author on public.status_views
  for select to authenticated
  using (
    viewer_id = (select auth.uid())
    or exists (
      select 1 from public.statuses s
       where s.id = status_views.status_id and s.user_id = (select auth.uid())
    )
  );

-- ------------------------------------------------------------
-- 4) سياسات التخزين (نفس باكت الميديا، مجلد 'status')
--
-- المسار: status/<uid>/<file> — مجلدين بالظبط زي باقي الباكت، فدالة
-- foldername بترجع {status, uid}.
-- ------------------------------------------------------------

drop policy if exists status_media_insert on storage.objects;
create policy status_media_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'chat-media'
    and array_length(storage.foldername(name), 1) = 2
    and (storage.foldername(name))[1] = 'status'
    and (storage.foldername(name))[2] = (select auth.uid())::text
  );

-- القراءة: أي مستخدم مسجّل، بس للملفات اللي بتخص حالة لسه شغالة ومسموح له يشوفها.
drop policy if exists status_media_read on storage.objects;
create policy status_media_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-media'
    and array_length(storage.foldername(name), 1) = 2
    and (storage.foldername(name))[1] = 'status'
    and exists (
      select 1 from public.statuses s
       where s.media_path = storage.objects.name
         and s.expires_at > now()
         and public.can_see_status(s.user_id)
    )
  );

drop policy if exists status_media_delete on storage.objects;
create policy status_media_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'chat-media'
    and array_length(storage.foldername(name), 1) = 2
    and (storage.foldername(name))[1] = 'status'
    and (storage.foldername(name))[2] = (select auth.uid())::text
  );

-- ------------------------------------------------------------
-- 5) التنظيف: الصفوف المنتهية وملفاتها
-- ------------------------------------------------------------

create or replace function public.cleanup_expired_statuses()
returns integer
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
declare
  v_deleted integer := 0;
  r record;
begin
  -- العميل لازم يكون مسموح. النداء من pg_cron مالوش مستخدم، فبيمشي.
  if (select auth.uid()) is not null and not public.is_allowed((select auth.uid())) then
    raise exception 'invite_required';
  end if;

  for r in
    select id, media_path
      from public.statuses
     where expires_at <= now()
  loop
    if r.media_path is not null then
      begin
        delete from storage.objects
         where bucket_id = 'chat-media' and name = r.media_path;
      exception when others then null;
      end;
    end if;

    delete from public.statuses where id = r.id;
    v_deleted := v_deleted + 1;
  end loop;

  return v_deleted;
end;
$$;

revoke execute on function public.cleanup_expired_statuses() from public, anon;
grant execute on function public.cleanup_expired_statuses() to authenticated;

-- لو pg_cron متاح على الخطة، الجدولة كل ساعة. لو مش متاح، التطبيق بينادي
-- الدالة بنفسه (مرة كل ساعة على الأكثر) فالسلوك واحد.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'cleanup_expired_statuses') then
      perform cron.unschedule('cleanup_expired_statuses');
    end if;
    perform cron.schedule(
      'cleanup_expired_statuses',
      '17 * * * *',
      'select public.cleanup_expired_statuses();'
    );
  end if;
exception when others then
  -- صلاحية على cron مش مضمونة لكل الأدوار؛ الجدولة بتحصل يدويًا من لوحة سوبابيز.
  null;
end;
$$;


-- ------------------------------------------------------------
-- 6) الإبلاغ عن الحالة
--
-- بلاغ واحد لكل مستخدم لكل حالة (unique)، والقراءة مقفولة على الجميع:
-- البلاغات بتتراجع من لوحة السوبابيز بـservice_role، ومش جزء من واجهة
-- المستخدم. الإدخال مسموح للمُبلّغ نفسه على حالة شغالة يشوفها.
-- ------------------------------------------------------------

create table if not exists public.status_reports (
  id          uuid primary key default gen_random_uuid(),
  status_id   uuid not null references public.statuses (id) on delete cascade,
  owner_id    uuid not null references auth.users (id) on delete cascade,
  reporter_id uuid not null references auth.users (id) on delete cascade,
  reason      text not null,
  created_at  timestamptz not null default now(),
  constraint status_report_reason_len check (char_length(reason) between 1 and 120),
  unique (status_id, reporter_id)
);

create index if not exists status_reports_status_idx on public.status_reports (status_id);

alter table public.status_reports enable row level security;

revoke all on public.status_reports from anon, authenticated;
grant insert on public.status_reports to authenticated;

drop policy if exists status_reports_insert_visible on public.status_reports;
create policy status_reports_insert_visible on public.status_reports
  for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and exists (
      select 1 from public.statuses s
       where s.id = status_reports.status_id
         and s.user_id = status_reports.owner_id
         and s.user_id <> (select auth.uid())
         and s.expires_at > now()
         and public.can_see_status(s.user_id)
    )
  );

commit;

-- التحقق بعد التطبيق:
--   select count(*) from public.statuses;                      -- 0
--   select * from pg_policies where tablename in ('statuses','status_views');
--   select proname from pg_proc where proname in ('can_see_status','cleanup_expired_statuses');

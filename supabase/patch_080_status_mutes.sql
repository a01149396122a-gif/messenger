-- patch_080_status_mutes.sql
-- كتم حالات أشخاص — على السيرفر بدل الجهاز.
--
-- الكتم اختيار عرض شخصي: المستخدم بيشوف الحالات بس مش عايز يشوف حالات
-- ناس معيّنين. تخزينه على السيرفر معناه إن الكتم يمشي مع الحساب على أي
-- جهاز (موبايل/ويب)، والعميل بيحتفظ بكاش محلي عشان الشريط يفتح فورًا.
--
-- الأعمدة دي هي اللي العميل بيستخدمها: user_id + author_id + muted_at.
-- مستقل عن جدول statuses (بيحتاج auth.users بس)، فترتيبه مش مهم بعد إنشاء الحسابات.
-- بيعيد نفسه بأمان.

begin;

create table if not exists public.muted_statuses (
  user_id   uuid not null references auth.users (id) on delete cascade,
  author_id uuid not null references auth.users (id) on delete cascade,
  muted_at  timestamptz not null default now(),
  primary key (user_id, author_id),
  constraint muted_statuses_not_self check (user_id <> author_id)
);

-- فهرس مساعد: كل استعلامات الشريط بتبدأ بـuser_id.
create index if not exists muted_statuses_user_idx on public.muted_statuses (user_id);

alter table public.muted_statuses enable row level security;

revoke all on public.muted_statuses from anon, authenticated;
grant select, insert, delete on public.muted_statuses to authenticated;

-- كل واحد بيدير كتمه هو بس: مفيش قراءة ولا كتابة على صفوف حد تاني.
drop policy if exists muted_statuses_select_own on public.muted_statuses;
create policy muted_statuses_select_own on public.muted_statuses
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists muted_statuses_insert_own on public.muted_statuses;
create policy muted_statuses_insert_own on public.muted_statuses
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and public.is_allowed((select auth.uid()))
  );

drop policy if exists muted_statuses_delete_own on public.muted_statuses;
create policy muted_statuses_delete_own on public.muted_statuses
  for delete to authenticated
  using (user_id = (select auth.uid()));

commit;

-- التحقق بعد التطبيق:
--   select column_name, data_type, is_nullable
--     from information_schema.columns
--    where table_schema = 'public' and table_name = 'muted_statuses'
--    order by ordinal_position;
--   -- user_id uuid not null · author_id uuid not null · muted_at timestamptz not null default now()
--   select policyname, cmd from pg_policies where tablename = 'muted_statuses';  -- 3 سياسات
--   insert into public.muted_statuses (user_id, author_id)
--     values (auth.uid(), '<other-uid>');                                       -- ينجح
--   insert into public.muted_statuses (user_id, author_id)
--     values (auth.uid(), auth.uid());                                          -- 23514 (مفيش كتم للنفس)

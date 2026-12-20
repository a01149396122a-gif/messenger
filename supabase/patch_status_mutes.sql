-- patch_status_mutes.sql
-- كتم حالات أشخاص — على السيرفر بدل الجهاز.
--
-- الكتم اختيار عرض شخصي: المستخدم بيشوف الحالات بس مش عايز يشوف حالات
-- ناس معيّنين. تخزينه على السيرفر معناه إن الكتم يمشي مع الحساب على أي
-- جهاز (موبايل/ويب)، والعميل بيحتفظ بكاش محلي عشان الشريط يفتح فورًا.
--
-- بيتطبق بعد 067، وبيعيد نفسه بأمان.

begin;

create table if not exists public.muted_statuses (
  user_id       uuid not null references auth.users (id) on delete cascade,
  muted_user_id uuid not null references auth.users (id) on delete cascade,
  created_at    timestamptz not null default now(),
  primary key (user_id, muted_user_id),
  constraint muted_statuses_not_self check (user_id <> muted_user_id)
);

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
--   select * from pg_policies where tablename = 'muted_statuses';   -- 3 سياسات
--   insert into public.muted_statuses (user_id, muted_user_id)
--     values (auth.uid(), '<other-uid>');                            -- ينجح

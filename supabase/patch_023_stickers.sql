-- patch_023b_stickers.sql
-- Stickers, phase 1: static webp only, per-user pack folders, private bucket.
-- APPLIED to mgfjceiordojeptwtspy on 2026-12-20, and proven with three real users.
--
-- This is patch_023 with three defects fixed. The storage policy bodies below are copied
-- verbatim from pg_policies as they exist in production, so this file and the live database
-- agree statement for statement.
--
--   1) STATEMENT ORDER. patch_023 created the storage policies before public.sticker_packs
--      existed -> ERROR 42P01: relation "public.sticker_packs" does not exist.
--      Order here: bucket -> tables -> RLS -> storage policies -> message type check.
--
--   2) FOLDER DEPTH IS TWO, NOT THREE. storage.foldername('uid/pack/file.webp') returns
--      {uid,pack}; the file name is not counted. patch_023 required array_length = 3, so every
--      legitimate upload was refused by row-level security.
--
--   3) UNQUALIFIED name INSIDE THE SUBQUERY. In
--        exists (select 1 from sticker_packs p where p.id::text = (storage.foldername(name))[2])
--      the bare `name` binds to sticker_packs.name, not the object's name, so the pack check
--      compared a display name as if it were a path. Inside the subquery it must be
--      storage.foldername(objects.name).
--
-- Known trade-off, deliberate: the select policy allows any signed-in user to read any sticker
-- file by path. That is what lets a recipient render a sticker for a pack they never installed,
-- and a join-based policy would race the message row and cost an unindexed scan per fetch on
-- the free tier. If packs ever become shareable outside messages, the tighter version is: an
-- index on public.messages ((metadata ->> 'path')) where deleted_at is null, plus a select
-- policy that EXISTS-matches that index for the object's path.
--
-- patch_023_stickers.sql
-- Stickers, phase 1: static webp only, per-user pack folders, private bucket.
--
-- NOT APPLIED. Written for review by the Supabase agent.
--
-- Shape:
--   * public.sticker_packs      one row per pack (owner = who created/imported it)
--   * public.stickers           one row per sticker file (path inside the bucket)
--   * public.user_sticker_packs who has a pack installed (a pack is only LISTED for
--                               its owner and for users who installed it)
--   * messages.type gains 'sticker'; the message carries metadata.path + metadata.pack_id,
--     so a recipient renders it by fetching the file — they never need the pack installed.
--
-- Storage layout (per user, like everything else):
--   stickers/<uid>/<pack_id>/<file>.webp
--   stickers/<uid>/<pack_id>/tray.webp
--
-- Static only: animated webp and .tgs are deliberately out of scope in phase 1.

begin;

-- ------------------------------------------------------------
-- 1) Bucket
-- ------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('stickers', 'stickers', false, 524288, array['image/webp'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- ------------------------------------------------------------
-- 2) الجداول
-- ------------------------------------------------------------
create table if not exists public.sticker_packs (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null references auth.users (id) on delete cascade,
  name       text not null,
  publisher  text not null default '',
  tray_path  text,
  animated   boolean not null default false,
  created_at timestamptz not null default now(),
  constraint sticker_pack_name_len check (char_length(name) between 1 and 60),
  constraint sticker_pack_publisher_len check (char_length(publisher) <= 60)
);

create index if not exists sticker_packs_owner_idx on public.sticker_packs (owner_id);

create table if not exists public.stickers (
  id         uuid primary key default gen_random_uuid(),
  pack_id    uuid not null references public.sticker_packs (id) on delete cascade,
  path       text not null,
  emojis     text not null default '',
  position   int not null default 0,
  created_at timestamptz not null default now(),
  constraint sticker_path_len check (char_length(path) between 1 and 300),
  unique (path)
);

create index if not exists stickers_pack_pos_idx on public.stickers (pack_id, position);

create table if not exists public.user_sticker_packs (
  user_id      uuid not null references auth.users (id) on delete cascade,
  pack_id      uuid not null references public.sticker_packs (id) on delete cascade,
  installed_at timestamptz not null default now(),
  primary key (user_id, pack_id)
);

-- ------------------------------------------------------------
-- 3) الصلاحيات (RLS)
-- ------------------------------------------------------------
alter table public.sticker_packs      enable row level security;
alter table public.stickers           enable row level security;
alter table public.user_sticker_packs enable row level security;

revoke all on public.sticker_packs, public.stickers, public.user_sticker_packs
  from anon, authenticated;
grant select, insert, update, delete on public.sticker_packs      to authenticated;
grant select, insert, delete         on public.stickers           to authenticated;
grant select, insert, delete         on public.user_sticker_packs to authenticated;

-- الباك بيبان لصاحبه أو للي مركّبه بس. أي حد تاني مش شايفه في القايمة،
-- لكنه لسه يقدر يشوف الستيكر لو وصلته رسالة بيه (الملف في البكت).
drop policy if exists sticker_packs_visible on public.sticker_packs;
create policy sticker_packs_visible on public.sticker_packs
  for select to authenticated
  using (
    owner_id = (select auth.uid())
    or exists (
      select 1 from public.user_sticker_packs u
       where u.pack_id = sticker_packs.id
         and u.user_id = (select auth.uid())
    )
  );

drop policy if exists sticker_packs_insert_own on public.sticker_packs;
create policy sticker_packs_insert_own on public.sticker_packs
  for insert to authenticated
  with check (owner_id = (select auth.uid()));

drop policy if exists sticker_packs_update_own on public.sticker_packs;
create policy sticker_packs_update_own on public.sticker_packs
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

drop policy if exists sticker_packs_delete_own on public.sticker_packs;
create policy sticker_packs_delete_own on public.sticker_packs
  for delete to authenticated
  using (owner_id = (select auth.uid()));

drop policy if exists stickers_select_visible on public.stickers;
create policy stickers_select_visible on public.stickers
  for select to authenticated
  using (
    exists (
      select 1 from public.sticker_packs p
       where p.id = stickers.pack_id
         and (
           p.owner_id = (select auth.uid())
           or exists (
             select 1 from public.user_sticker_packs u
              where u.pack_id = p.id and u.user_id = (select auth.uid())
           )
         )
    )
  );

drop policy if exists stickers_insert_own on public.stickers;
create policy stickers_insert_own on public.stickers
  for insert to authenticated
  with check (
    exists (
      select 1 from public.sticker_packs p
       where p.id = stickers.pack_id and p.owner_id = (select auth.uid())
    )
  );

drop policy if exists stickers_delete_own on public.stickers;
create policy stickers_delete_own on public.stickers
  for delete to authenticated
  using (
    exists (
      select 1 from public.sticker_packs p
       where p.id = stickers.pack_id and p.owner_id = (select auth.uid())
    )
  );

drop policy if exists user_sticker_packs_own on public.user_sticker_packs;
create policy user_sticker_packs_own on public.user_sticker_packs
  for select to authenticated
  using (user_id = (select auth.uid()));

-- التركيب: بتضيف صف لنفسك لأي باك موجود (زي لينك باك في واتساب)
drop policy if exists user_sticker_packs_install on public.user_sticker_packs;
create policy user_sticker_packs_install on public.user_sticker_packs
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists user_sticker_packs_uninstall on public.user_sticker_packs;
create policy user_sticker_packs_uninstall on public.user_sticker_packs
  for delete to authenticated
  using (user_id = (select auth.uid()));

-- ------------------------------------------------------------
-- 4) سياسات التخزين (تحت الجداول، لأنها بتستشير sticker_packs)
--
-- الأجسام تحت منقولة حرفيًا من pg_policies بعد التطبيق، مش معاد كتابتها.
-- ------------------------------------------------------------
drop policy if exists stickers_insert on storage.objects;
create policy stickers_insert on storage.objects
  for insert to authenticated
  with check (((bucket_id = 'stickers'::text) AND (array_length(storage.foldername(name), 1) = 2) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND (EXISTS ( SELECT 1
   FROM sticker_packs p
  WHERE (((p.id)::text = (storage.foldername(objects.name))[2]) AND (p.owner_id = ( SELECT auth.uid() AS uid)))))));

drop policy if exists stickers_delete on storage.objects;
create policy stickers_delete on storage.objects
  for delete to authenticated
  using (((bucket_id = 'stickers'::text) AND (array_length(storage.foldername(name), 1) = 2) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

-- قراءة: أي مستخدم مسجّل. السبب إن الستيكر بيوصل في رسالة، والمستقبل مش لازم
-- يكون مركّب الباك عشان يشوفه. الملف نفسه مش سر: صاحبه بعته بنفسه في محادثة.
drop policy if exists stickers_read on storage.objects;
create policy stickers_read on storage.objects
  for select to authenticated
  using ((bucket_id = 'stickers'::text));

-- ------------------------------------------------------------
-- 5) نوع الرسالة: sticker
-- ------------------------------------------------------------
alter table public.messages drop constraint messages_type_check;
alter table public.messages add constraint messages_type_check
  check (type = any (array[
    'text'::text, 'image'::text, 'file'::text, 'voice'::text,
    'sticker'::text, 'system'::text
  ]));

commit;

-- التحقق بعد التطبيق:
--   select count(*) from storage.buckets where id = 'stickers';           -- 1
--   select tgname from pg_trigger where tgrelid = 'public.messages'::regclass;
--   -- لازم تكون التريجرات زي ما هي (مفيش تغيير فيها)
--   insert into public.messages (chat_id, sender_id, content, type)
--     values ('<chat>', auth.uid(), 'sticker', 'sticker');                -- ينجح

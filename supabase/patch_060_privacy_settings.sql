-- Settings and explicit, owner-managed privacy contacts. No live data is removed.
-- Apply together with 061-063 after validating the installed schema in staging.
begin;

alter table public.profiles add column if not exists about text;

alter table public.profiles drop constraint if exists profiles_about_len;
alter table public.profiles
  add constraint profiles_about_len
  check (about is null or char_length(about) <= 139);

comment on column public.profiles.about is
  'النبذة (حالة واتساب). قراءتها محكومة بـ privacy_settings.about وcan_see_profile_field()؛ '
  'العميل بيقراها من profile_card() مش من الجدول.';

-- ============================================================
-- 2) إعدادات الخصوصية
-- ============================================================

create table if not exists public.privacy_settings (
  user_id            uuid primary key references auth.users (id) on delete cascade,

  -- مين يشوف كل حاجة: everyone | contacts | nobody
  last_seen          text not null default 'everyone'
                     check (last_seen     in ('everyone', 'contacts', 'nobody')),
  profile_photo      text not null default 'everyone'
                     check (profile_photo in ('everyone', 'contacts', 'nobody')),
  about              text not null default 'everyone'
                     check (about         in ('everyone', 'contacts', 'nobody')),
  status             text not null default 'everyone'
                     check (status        in ('everyone', 'contacts', 'nobody')),

  -- علامات القراءة: false = علامة "تمت القراءة" مش بتتبعت للطرف التاني
  read_receipts      boolean not null default true,

  -- شبكات التحميل التلقائي للميديا: مجموعة جزئية من wifi/mobile/roaming
  media_auto_download text[] not null default array['wifi', 'mobile', 'roaming']::text[],

  updated_at         timestamptz not null default now(),

  constraint privacy_settings_media_networks
    check (media_auto_download <@ array['wifi', 'mobile', 'roaming']::text[])
);

comment on table public.privacy_settings is
  'صف واحد لكل مستخدم: مين يشوف آخر ظهوره/صورته/نبذته/حالته، علامات القراءة، '
  'والتحميل التلقائي للميديا. القراءة والكتابة لصاحب الصف بس (RLS)؛ '
  'قراءة بيانات الآخرين بتمر من can_see_profile_field() وreadable_profile_card().';

alter table public.privacy_settings enable row level security;

drop policy if exists privacy_settings_select_own on public.privacy_settings;
create policy privacy_settings_select_own on public.privacy_settings
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists privacy_settings_insert_own on public.privacy_settings;
create policy privacy_settings_insert_own on public.privacy_settings
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists privacy_settings_update_own on public.privacy_settings;
create policy privacy_settings_update_own on public.privacy_settings
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

revoke all on public.privacy_settings from public, anon, authenticated;
grant select on public.privacy_settings to authenticated;
grant update (last_seen, profile_photo, about, status, read_receipts, media_auto_download)
  on public.privacy_settings to authenticated;
grant all on public.privacy_settings to service_role;
-- مفيش delete: الصف بيمشي مع الحساب (on delete cascade).

-- updated_at بيتكتب على السيرفر، مش من العميل
create or replace function public.tg_privacy_touch()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

revoke execute on function public.tg_privacy_touch() from public, anon, authenticated;

drop trigger if exists privacy_settings_touch on public.privacy_settings;
create trigger privacy_settings_touch
  before update on public.privacy_settings
  for each row execute function public.tg_privacy_touch();

-- صف افتراضي لكل بروفايل جديد، من غير ما التطبيق يفتكره
create or replace function public.tg_privacy_defaults()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.privacy_settings (user_id) values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

revoke execute on function public.tg_privacy_defaults() from public, anon, authenticated;

drop trigger if exists profiles_privacy_defaults on public.profiles;
create trigger profiles_privacy_defaults
  after insert on public.profiles
  for each row execute function public.tg_privacy_defaults();

-- الحسابات الموجودة: الصف الافتراضي (everyone) — نفس سلوك ما قبل الترحيل
insert into public.privacy_settings (user_id)
select p.id from public.profiles p
on conflict (user_id) do nothing;

create table if not exists public.privacy_contacts (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  contact_id uuid not null references public.profiles(id) on delete cascade,
  primary key (owner_id, contact_id),
  check (owner_id <> contact_id)
);
create index if not exists privacy_contacts_by_contact on public.privacy_contacts(contact_id);
alter table public.privacy_contacts enable row level security;
revoke all on table public.privacy_contacts from public, anon, authenticated;
grant select, delete on table public.privacy_contacts to authenticated;
drop policy if exists privacy_contacts_read_own on public.privacy_contacts;
create policy privacy_contacts_read_own on public.privacy_contacts
  for select to authenticated using (owner_id = (select auth.uid()));
drop policy if exists privacy_contacts_remove_own on public.privacy_contacts;
create policy privacy_contacts_remove_own on public.privacy_contacts
  for delete to authenticated using (owner_id = (select auth.uid()));

create or replace function public.add_privacy_contact(p_username text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
  contact uuid;
begin
  if me is null or not coalesce(public.is_allowed(me),false) then
    raise exception 'invite_required';
  end if;
  select p.id into contact from public.profiles p
    where p.username = lower(btrim(p_username)) and p.onboarded;
  if contact is null or contact = me then
    raise exception 'privacy_contact_not_found';
  end if;
  insert into public.privacy_contacts(owner_id, contact_id) values (me, contact)
    on conflict do nothing;
end;
$$;

create or replace function public.list_privacy_contacts()
returns table(id uuid, username text, display_name text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.username, p.display_name
    from public.privacy_contacts c join public.profiles p on p.id = c.contact_id
   where c.owner_id = (select auth.uid())
     and public.is_allowed((select auth.uid()))
   order by p.display_name, p.id;
$$;

revoke all on function public.add_privacy_contact(text), public.list_privacy_contacts() from public, anon, authenticated;
grant execute on function public.add_privacy_contact(text), public.list_privacy_contacts() to authenticated;

-- This function only evaluates the authenticated viewer, never a supplied viewer.
-- A viewer opening a chat or adding the owner to their own list grants no access.
create or replace function public.can_see_profile_field(p_owner uuid, p_field text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  viewer uuid := (select auth.uid());
  audience text;
begin
  if viewer is null or p_owner is null or p_field is null or p_field not in
      ('last_seen', 'profile_photo', 'about', 'status') then return false; end if;
  if viewer = p_owner then return true; end if;
  if not coalesce(public.is_allowed(viewer),false) then return false; end if;
  if exists (select 1 from public.blocked_users b
      where (b.blocker_id = p_owner and b.blocked_id = viewer)
         or (b.blocker_id = viewer and b.blocked_id = p_owner)) then return false; end if;
  select case p_field when 'last_seen' then s.last_seen
                       when 'profile_photo' then s.profile_photo
                       when 'about' then s.about
                       when 'status' then s.status end
    into audience from public.privacy_settings s where s.user_id = p_owner;
  return case audience when 'everyone' then true when 'contacts' then exists (
    select 1 from public.privacy_contacts c where c.owner_id = p_owner and c.contact_id = viewer
  ) else false end;
end;
$$;
revoke all on function public.can_see_profile_field(uuid,text) from public, anon, authenticated;
grant execute on function public.can_see_profile_field(uuid,text) to authenticated;
commit;

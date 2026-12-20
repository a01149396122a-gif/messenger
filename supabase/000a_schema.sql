-- 000a_schema.sql
-- Base schema for the messenger, exactly as applied to project mgfjceiordojeptwtspy
-- on 2026-12-19 at about 22:56 EET, before any patch file existed.
--
-- NOTE ON ORDER: this was applied first, before patch_001. It is numbered 000a because
-- the private schema (000b) went in right after it and also before patch_001.
--
-- Two defects in the file the builder sent were fixed before running it:
--   1) nine missing `$$;` terminators on function bodies (the file would not parse),
--   2) two grant lines for public.find_user_by_username(), a function that does not exist.
-- Nothing else was changed. The original, broken file is schema-8fb566fe.sql.

-- ============================================================
--  رسايل — سكيما Supabase كاملة (جداول + RLS + دوال)
--  شغّلها مرة واحدة في: Supabase Dashboard → SQL Editor → New query
--  آمنة تتشغّل أكتر من مرة (idempotent) على قاعدة فاضية.
-- ============================================================

create extension if not exists pgcrypto;

-- ============================================================
-- 1) الجداول
-- ============================================================

-- بروفايل كل مستخدم. الـ id هو نفس auth.users.id
create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  username     text not null unique,           -- lowercase إنجليزي فقط
  display_name text not null,
  avatar_url   text,
  onboarded    boolean not null default false,  -- خلّص اختيار الـ username؟
  last_seen_at timestamptz not null default now(),  -- آخر نشاط (للإشعارات)
  created_at   timestamptz not null default now(),
  constraint profiles_username_format check (username ~ '^[a-z0-9_]{3,20}$'),
  constraint profiles_display_name_len check (char_length(display_name) between 1 and 40)
);

-- المحادثات: فردية (direct) أو مجموعة (group)
-- seq: عدّاد متزايد لكل محادثة، بيتزوّد في تريجر عند كل رسالة
create table if not exists public.chats (
  id                uuid primary key default gen_random_uuid(),
  type              text not null check (type in ('direct', 'group')),
  title             text not null default '',
  photo_url         text,
  direct_key        text unique,               -- للفردية فقط: least(uid)||'|'||greatest(uid)
  seq               bigint not null default 0,
  created_by        uuid not null references auth.users (id),
  created_at        timestamptz not null default now(),
  last_message_text text not null default '',
  last_message_at   timestamptz not null default now(),
  last_sender_id    uuid
);

-- عضوية المحادثة + الدور
create table if not exists public.chat_members (
  chat_id   uuid not null references public.chats (id) on delete cascade,
  user_id   uuid not null references auth.users (id) on delete cascade,
  role      text not null default 'member'
            check (role in ('owner', 'admin', 'member', 'reader')),
  joined_at timestamptz not null default now(),
  primary key (chat_id, user_id)
);

-- الرسائل. seq بيتحسب على السيرفر ومش قابل للتعديل من التطبيق
create table if not exists public.messages (
  id         uuid primary key default gen_random_uuid(),
  chat_id    uuid not null references public.chats (id) on delete cascade,
  sender_id  uuid not null references auth.users (id),
  seq        bigint not null,
  content    text not null,
  type       text not null default 'text' check (type in ('text', 'image', 'system')),
  created_at timestamptz not null default now(),
  edited_at  timestamptz,
  deleted_at timestamptz,                       -- حذف ناعم: مفيش DELETE حقيقي
  constraint messages_content_len check (char_length(content) between 1 and 4000),
  constraint messages_chat_seq_unique unique (chat_id, seq)
);

-- توكنات الإشعارات (FCM) لكل جهاز
create table if not exists public.device_tokens (
  user_id    uuid not null references auth.users (id) on delete cascade,
  token      text not null,
  platform   text not null default 'android',
  updated_at timestamptz not null default now(),
  primary key (user_id, token)
);

-- جدول النشاط: بيتكتب فيه صف كل كام ساعة عشان المشروع المجاني ما يتوقفش
create table if not exists public.activity_pings (
  id         bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  source     text not null default 'job',   -- 'app' أو 'cron'
  user_id    uuid references auth.users (id) on delete set null
);

-- توكن واحد = مستخدم واحد. لو نفس الجهاز سجّل دخول بحساب تاني،
-- التوكن بيتشال من الحساب القديم (وإلا الإشعارات تروح لحد غلط).
delete from public.device_tokens
 where ctid not in (select max(ctid) from public.device_tokens group by token);
create unique index if not exists device_tokens_token_uidx on public.device_tokens (token);

create index if not exists messages_chat_seq_idx  on public.messages (chat_id, seq desc);
create index if not exists chat_members_user_chat_idx on public.chat_members (user_id, chat_id);
create index if not exists chats_last_msg_idx     on public.chats (last_message_at desc);
create index if not exists messages_sender_recent_idx on public.messages (sender_id, created_at desc);

-- ============================================================
-- 2) التريجرات (الحسابات اللي لازم تحصل على السيرفر)
-- ============================================================

-- بياخد قفل على صف المحادثة، يزوّد seq، ويكتب آخر رسالة — كله في جملة واحدة
create or replace function public.tg_message_seq()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.chats
     set seq               = chats.seq + 1,
         last_message_text = left(new.content, 140),
         last_message_at   = new.created_at,
         last_sender_id    = new.sender_id
   where id = new.chat_id
  returning seq into new.seq;

  if new.seq is null then
    raise exception 'chat % not found', new.chat_id;
  end if;
  return new;
end;
$$;

drop trigger if exists messages_set_seq on public.messages;
create trigger messages_set_seq
  before insert on public.messages
  for each row execute function public.tg_message_seq();

-- حد أقصى 30 رسالة في الدقيقة لكل مستخدم (على كل محادثاته)
create or replace function public.tg_rate_limit_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_recent int;
begin
  select count(*) into v_recent
    from public.messages
   where sender_id = new.sender_id
     and created_at > now() - interval '1 minute';

  if v_recent >= 30 then
    raise exception 'rate limit: 30 رسالة في الدقيقة كحد أقصى';
  end if;
  return new;
end;
$$;

drop trigger if exists messages_rate_limit on public.messages;
create trigger messages_rate_limit
  before insert on public.messages
  for each row execute function public.tg_rate_limit_message();

-- يمنع تغيير seq / chat_id / sender_id، ويمنع غير الكاتب من تعديل النص
create or replace function public.tg_guard_message_update()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.chat_id <> old.chat_id or new.sender_id <> old.sender_id or new.seq <> old.seq then
    raise exception 'chat_id / sender_id / seq غير قابلة للتعديل';
  end if;

  -- الحذف الناعم بيمسح النص نفسه من الصف، مش بس بيعلّمه
  if new.deleted_at is not null and old.deleted_at is null then
    new.content := '';
    new.edited_at := null;

    -- ونمسحه من معاينة آخر رسالة في المحادثة
    update public.chats
       set last_message_text = coalesce((
             select left(m.content, 140)
               from public.messages m
              where m.chat_id = new.chat_id
                and m.deleted_at is null
                and m.id <> new.id
              order by m.seq desc
              limit 1), '')
     where id = new.chat_id;
  end if;

  -- الكاتب بس يعدّل النص، ومفيش تعديل على رسالة محذوفة
  if new.content is distinct from old.content
     and old.sender_id <> (select auth.uid())
     and new.deleted_at is null then
    raise exception 'الكاتب بس هو اللي يعدّل نص رسالته';
  end if;

  return new;
end;
$$;

drop trigger if exists messages_guard_update on public.messages;
create trigger messages_guard_update
  before update on public.messages
  for each row execute function public.tg_guard_message_update();

-- ============================================================
-- 3) دوال الصلاحيات (security definer عشان مفيش تكرار لا نهائي في RLS)
-- ============================================================

create or replace function public.is_chat_member(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.chat_members
     where chat_id = p_chat and user_id = (select auth.uid())
  );
$$;

create or replace function public.chat_role(p_chat uuid)
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select role from public.chat_members
   where chat_id = p_chat and user_id = (select auth.uid())
   limit 1;
$$;

-- يقدر يكتب رسايل: owner / admin / member (الـ reader للقراءة بس)
create or replace function public.chat_can_write(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(public.chat_role(p_chat) in ('owner', 'admin', 'member'), false);
$$;

-- هل المستخدم أكّد إيميله؟ (أو اتأكد تلقائيًا لأن "Confirm email" مقفول)
-- بنقرا من auth.users لأن العمود ده هو المصدر الحقيقي، مش التوكن.
create or replace function public.is_verified()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from auth.users u
     where u.id = (select auth.uid())
       and u.email_confirmed_at is not null
  );
$$;

create or replace function public.chat_is_admin(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(public.chat_role(p_chat) in ('owner', 'admin'), false);
$$;

-- ============================================================
-- 4) RLS — ده قلب الصلاحيات
-- ============================================================

alter table public.profiles      enable row level security;
alter table public.chats         enable row level security;
alter table public.chat_members  enable row level security;
alter table public.messages      enable row level security;
alter table public.device_tokens enable row level security;

-- ---------- profiles ----------
-- أي مستخدم مسجّل يقدر يقرأ البروفايلات (لازم للبحث عن username)
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select to authenticated
  using (true);

drop policy if exists profiles_insert_self on public.profiles;
create policy profiles_insert_self on public.profiles
  for insert to authenticated
  with check (id = (select auth.uid()));

-- الاسم الظاهر والأفاتار بس. اسم المستخدم بيتغيّر من دالة claim_username بس،
-- والحماية من تغييره هنا بصلاحيات الأعمدة مش بشرط في السياسة.
drop policy if exists profiles_update_self on public.profiles;
create policy profiles_update_self on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- ---------- chats ----------
-- بتشوف المحادثة بس لو انت عضو فيها
drop policy if exists chats_select_member on public.chats;
create policy chats_select_member on public.chats
  for select to authenticated
  using (public.is_chat_member(id));

-- مفيش insert/delete مباشر: الإنشاء بيحصل من الدوال تحت (create_direct_chat / create_group_chat)
drop policy if exists chats_update_admin on public.chats;
create policy chats_update_admin on public.chats
  for update to authenticated
  using (public.chat_is_admin(id))
  with check (public.chat_is_admin(id));

-- ---------- chat_members ----------
-- بتشوف أعضاء المحادثات اللي انت فيها بس
drop policy if exists chat_members_select_member on public.chat_members;
create policy chat_members_select_member on public.chat_members
  for select to authenticated
  using (public.is_chat_member(chat_id));

-- مفيش insert/update/delete مباشر: كله عن طريق دوال add_chat_member / set_member_role / remove_chat_member / leave_chat

-- ---------- messages ----------
drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (public.is_chat_member(chat_id));

drop policy if exists messages_insert_writer on public.messages;
create policy messages_insert_writer on public.messages
  for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and public.chat_can_write(chat_id)
    and type <> 'system'
    and public.is_verified()
  );

-- الكاتب يعدّل نص رسالته أو يحذفها حذف ناعم
drop policy if exists messages_update_own on public.messages;
create policy messages_update_own on public.messages
  for update to authenticated
  using (sender_id = (select auth.uid()) and deleted_at is null)
  with check (sender_id = (select auth.uid()));

-- الأدمن/المالك يحذف رسالة غيره حذف ناعم (تريجر فوق بيمنع تعديل النص)
drop policy if exists messages_soft_delete_moderator on public.messages;
create policy messages_soft_delete_moderator on public.messages
  for update to authenticated
  using (public.chat_is_admin(chat_id) and deleted_at is null)
  with check (public.chat_is_admin(chat_id) and deleted_at is not null);

-- ---------- device_tokens ----------
drop policy if exists device_tokens_own on public.device_tokens;
create policy device_tokens_own on public.device_tokens
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- ============================================================
-- 5) صلاحيات الأعمدة (حماية إضافية فوق RLS)
-- ============================================================
-- ملاحظة مهمة: من 2026 المشاريع الجديدة في Supabase مابتديش صلاحيات تلقائية
-- على جداول public. من غير grant صريح، الـ Data API بيرجع
-- "permission denied for table ..." حتى لو سياسات RLS صح.
-- عشان كده كل صلاحية مكتوبة هنا بالاسم، ومفيش اعتماد على أي افتراضي.

grant usage on schema public to anon, authenticated, service_role;

-- anon: مفيش أي وصول — التطبيق كله بعد تسجيل الدخول
revoke all on public.profiles       from anon;
revoke all on public.chats          from anon;
revoke all on public.chat_members   from anon;
revoke all on public.messages       from anon;
revoke all on public.device_tokens  from anon;
revoke all on public.activity_pings from anon;

-- التطبيق (authenticated)
grant select, insert on public.profiles to authenticated;
revoke update on public.profiles from authenticated;
grant update (display_name, avatar_url) on public.profiles to authenticated;

grant select on public.chats to authenticated;
revoke update on public.chats from authenticated;
grant update (title, photo_url) on public.chats to authenticated;

grant select on public.chat_members to authenticated;

grant select on public.messages to authenticated;
revoke update on public.messages from authenticated;
grant update (content, edited_at, deleted_at) on public.messages to authenticated;
grant insert (chat_id, sender_id, content, type) on public.messages to authenticated;

grant select, insert, update, delete on public.device_tokens to authenticated;

-- service_role: الريليه والوظايف المجدولة (بيتخطى RLS، بس لسه محتاج grants)
grant select on public.profiles      to service_role;
grant select on public.chats         to service_role;
grant select on public.chat_members  to service_role;
grant select on public.messages      to service_role;
grant select, insert, update, delete on public.device_tokens to service_role;
grant select, insert on public.activity_pings to service_role;

-- ============================================================
-- 6) دوال إدارة المحادثات (SECURITY DEFINER + فحص صلاحية جوه)
-- ============================================================

-- محادثة فردية: لو موجودة يرجّعها، لو لأ ينشئها
-- ============================================================
-- 6b) بروفايل تلقائي لكل مستخدم جديد + اختيار الـ username
-- ============================================================

-- أي تسجيل جديد بياخد صف بروفايل فورًا (باسم مؤقت)، فمستحيل يبقى فيه
-- مستخدم في auth.users من غير بروفايل.
create or replace function public.tg_handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, username, display_name, onboarded)
  values (
    new.id,
    'u' || substr(replace(new.id::text, '-', ''), 1, 12),  -- اسم مؤقت فريد
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''), 'مستخدم'),
    false
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.tg_handle_new_user();

-- الاسم المؤقت ده مش اختيار المستخدم، فمش بيتقفل. الدالة دي هي الطريق الوحيد
-- لتثبيت username (وعشان كده صلاحية تعديل العمود مسحوبة من التطبيق).
create or replace function public.claim_username(p_username text, p_display_name text default null)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_name    text := lower(trim(coalesce(p_username, '')));
  v_display text := nullif(trim(coalesce(p_display_name, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if v_name !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'صيغة اسم المستخدم غلط';
  end if;

  insert into public.profiles (id, username, display_name, onboarded)
  values (v_me, v_name, coalesce(v_display, 'مستخدم'), true)
  on conflict (id) do update
     set username     = excluded.username,
         display_name = coalesce(v_display, public.profiles.display_name),
         onboarded    = true
   where public.profiles.onboarded = false
      or public.profiles.username = excluded.username;
end;
$$;

-- اللي اتسجل قبل ما نضيف عمود onboarded: لو اسمه مش placeholder نعتبره خلّص
update public.profiles
   set onboarded = true
 where onboarded = false
   and username !~ '^u[0-9a-f]{12}$';

-- آخر نشاط للمستخدم — بيتنادي من التطبيق وهو مفتوح، والإشعارات بتستخدمه
-- عشان ما تزعجش حد قاعد قدام الشاشة.
create or replace function public.touch_last_seen()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then return; end if;

  update public.profiles set last_seen_at = now() where id = v_me;

  -- نشاط حقيقي: التطبيق فاتح. بنسجّل صف واحد كل 10 دقايق كحد أقصى
  -- عشان الجدول ما يتضخمش، وكمان عشان المشروع المجاني ما يتوقفش.
  if not exists (
    select 1
      from public.activity_pings
     where user_id = v_me
       and created_at > now() - interval '10 minutes'
  ) then
    insert into public.activity_pings (source, user_id) values ('app', v_me);
  end if;
end;
$$;

-- تسجيل توكن الجهاز. الدالة دي بتشيل التوكن من أي حساب تاني الأول،
-- لأن توكن FCM بيمثّل الجهاز مش الحساب.
create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_token text := trim(coalesce(p_token, ''));
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if length(v_token) < 20 then raise exception 'token غير صالح'; end if;

  delete from public.device_tokens
   where token = v_token and user_id <> v_me;

  insert into public.device_tokens (user_id, token, platform, updated_at)
  values (v_me, v_token, coalesce(nullif(trim(p_platform), ''), 'android'), now())
  on conflict (user_id, token) do update
    set platform   = excluded.platform,
        updated_at = now();
end;
$$;

-- بيتمسح توكن الجهاز وقت تسجيل الخروج، عشان مفيش إشعارات تتبعت
-- لجهاز خرج من الحساب.
create or replace function public.unregister_device_token(p_token text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_token text := trim(coalesce(p_token, ''));
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if v_token = '' then return; end if;

  delete from public.device_tokens
   where token = v_token and user_id = v_me;
end;
$$;

-- ============================================================
-- 6c) لما عضو يتشال: بلّغ على قناة المحادثة عشان التطبيق يقفل الشات
-- ============================================================

create or replace function public.tg_member_removed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform realtime.send(
    jsonb_build_object('event', 'member_removed', 'user_id', old.user_id),
    'member_removed',
    'chat:' || old.chat_id::text,
    true
  );
  return null;
end;
$$;

drop trigger if exists chat_members_removed on public.chat_members;
create trigger chat_members_removed
  after delete on public.chat_members
  for each row execute function public.tg_member_removed();

create or replace function public.create_direct_chat(p_other uuid)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_key  text;
  v_chat uuid;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if p_other is null or p_other = v_me then raise exception 'invalid peer'; end if;
  if not exists (select 1 from public.profiles where id = p_other) then
    raise exception 'user not found';
  end if;

  v_key := least(v_me::text, p_other::text) || '|' || greatest(v_me::text, p_other::text);

  -- إدخال واحد ذرّي بدل "اقرأ بعدين اكتب" (اللي بيتسابق لو اتنين ضغطوا في نفس اللحظة)
  insert into public.chats (type, direct_key, created_by, last_message_at)
  values ('direct', v_key, v_me, now())
  on conflict (direct_key) do nothing
  returning id into v_chat;

  if v_chat is null then
    -- كانت موجودة خلاص — نرجّعها زي ما هي
    select id into v_chat from public.chats where direct_key = v_key;
    if v_chat is null then raise exception 'could not open chat'; end if;
    return v_chat;
  end if;

  insert into public.chat_members (chat_id, user_id, role) values
    (v_chat, v_me, 'owner'),
    (v_chat, p_other, 'member');

  return v_chat;
end;
$$;

-- مجموعة جديدة: المنشئ owner وباقي الأعضاء member
create or replace function public.create_group_chat(p_title text, p_members uuid[])
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_chat uuid;
  v_m    uuid;
  v_list uuid[];
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'title required'; end if;

  -- تنظيف القايمة: بدون تكرار وبدون المنشئ نفسه
  select coalesce(array_agg(distinct x), '{}')
    into v_list
    from unnest(coalesce(p_members, '{}')) as x
   where x is not null and x <> v_me;

  if array_length(v_list, 1) is null or array_length(v_list, 1) < 1 then
    raise exception 'at least one member';
  end if;
  if array_length(v_list, 1) > 249 then
    raise exception 'too many members';
  end if;

  -- كل عضو لازم يكون له بروفايل فعلي
  if exists (
    select 1 from unnest(v_list) as m(id)
     where not exists (select 1 from public.profiles p where p.id = m.id)
  ) then
    raise exception 'فيه عضو مش موجود';
  end if;

  insert into public.chats (type, title, created_by, last_message_at)
  values ('group', left(trim(p_title), 80), v_me, now())
  returning id into v_chat;

  insert into public.chat_members (chat_id, user_id, role) values (v_chat, v_me, 'owner');

  foreach v_m in array v_list loop
    insert into public.chat_members (chat_id, user_id, role)
    values (v_chat, v_m, 'member')
    on conflict do nothing;
  end loop;

  return v_chat;
end;
$$;

create or replace function public.add_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;

  -- المحادثة الفردية بين اتنين بالظبط — مفيش عضو تالت يتضاف
  if (select type from public.chats where id = p_chat) = 'direct' then
    raise exception 'المحادثة الفردية ما بتقبلش أعضاء جداد';
  end if;

  if p_user is null or not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'user not found';
  end if;
  if (select count(*) from public.chat_members where chat_id = p_chat) >= 250 then
    raise exception 'chat is full';
  end if;
  insert into public.chat_members (chat_id, user_id, role)
  values (p_chat, p_user, 'member')
  on conflict do nothing;
end;
$$;

create or replace function public.set_member_role(p_chat uuid, p_user uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_my_role     text := public.chat_role(p_chat);
  v_their_role  text;
  v_owner_count int;
  v_admin_count int;
begin
  select role into v_their_role
    from public.chat_members where chat_id = p_chat and user_id = p_user;
  if v_my_role is null then
    raise exception 'انت مش عضو في المحادثة';
  end if;

  if v_their_role is null then
    raise exception 'العضو مش موجود في المحادثة';
  end if;

  if v_my_role not in ('owner', 'admin') then
    raise exception 'الأدمن أو المالك بس';
  end if;
  if p_role not in ('owner', 'admin', 'member', 'reader') then
    raise exception 'دور غير معروف';
  end if;

  select count(*) into v_owner_count
    from public.chat_members where chat_id = p_chat and role = 'owner';
  select count(*) into v_admin_count
    from public.chat_members where chat_id = p_chat and role in ('owner', 'admin');

  -- الأدمن مش بيتحكم في أدمن تاني ولا في المالك، ومش بيرقّي حد لمالك
  if v_my_role = 'admin' then
    if v_their_role in ('owner', 'admin') then
      raise exception 'المالك بس اللي يغيّر دور أدمن أو مالك';
    end if;
    if p_role = 'owner' then
      raise exception 'المالك بس اللي يرقّي لمالك';
    end if;
  end if;

  -- آخر مالك ما ينزلش من مكانه (المحادثة تبقى بلا مالك)
  if v_their_role = 'owner' and p_role <> 'owner' and v_owner_count <= 1 then
    raise exception 'لازم تسلّم الملكية لحد تاني الأول';
  end if;

  -- مفيش حد يجرّد نفسه من الإدارة وهو آخر واحد فيها
  if p_user = (select auth.uid())
     and v_my_role in ('owner', 'admin')
     and p_role in ('member', 'reader')
     and v_admin_count <= 1 then
    raise exception 'مفيش أدمن تاني — رقّي حد الأول';
  end if;

  update public.chat_members set role = p_role where chat_id = p_chat and user_id = p_user;
end;
$$;

create or replace function public.remove_chat_member(p_chat uuid, p_user uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_my_role     text := public.chat_role(p_chat);
  v_their_role  text;
  v_owner_count int;
begin
  select role into v_their_role
    from public.chat_members where chat_id = p_chat and user_id = p_user;
  if v_their_role is null then return; end if;

  if v_my_role is null then
    raise exception 'انت مش عضو في المحادثة';
  end if;

  select count(*) into v_owner_count
    from public.chat_members where chat_id = p_chat and role = 'owner';

  -- خروج عضو بنفسه
  if p_user = (select auth.uid()) then
    if v_their_role = 'owner' and v_owner_count <= 1 then
      raise exception 'لازم تسلّم ملكية المجموعة لحد تاني الأول';
    end if;
    delete from public.chat_members where chat_id = p_chat and user_id = p_user;
    return;
  end if;

  if v_my_role not in ('owner', 'admin') then
    raise exception 'الأدمن أو المالك بس';
  end if;
  if v_their_role = 'owner' then
    raise exception 'مينفعش تشيل المالك';
  end if;
  if v_my_role = 'admin' and v_their_role = 'admin' then
    raise exception 'الأدمن مش بيشيل أدمن تاني';
  end if;

  delete from public.chat_members where chat_id = p_chat and user_id = p_user;
end;
$$;

-- نبضة النشاط: بتنادي عليها وظيفة مجدولة كل كام ساعة.
-- لازم INSERT في جدول فعلي — استدعاء دالة فاضية مش بيتحسب نشاط.
create or replace function public.keepalive(p_source text default 'job')
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.activity_pings (source) values (left(coalesce(p_source, 'job'), 40));
end;
$$;

-- مفيش سياسات على activity_pings: الخدمة بس (service_role) اللي تكتب
alter table public.activity_pings enable row level security;
revoke all on public.activity_pings from anon, authenticated;

-- ============================================================
-- 7) فيو قائمة المحادثات (استعلام واحد بدل 3)
--    security_invoker = true يعني RLS الجداول الأصلية بتتطبق
-- ============================================================
create or replace view public.chat_list
with (security_invoker = true) as
select
  c.id,
  c.type,
  c.title,
  c.photo_url,
  c.direct_key,
  c.seq,
  c.last_message_text,
  c.last_message_at,
  c.last_sender_id,
  m.role as my_role,
  (
    select coalesce(json_agg(json_build_object(
      'user_id', cm.user_id,
      'role', cm.role,
      'username', p.username,
      'display_name', p.display_name,
      'avatar_url', p.avatar_url
    )), '[]'::json)
    from public.chat_members cm
    join public.profiles p on p.id = cm.user_id
    where cm.chat_id = c.id
  ) as members
from public.chats c
join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid());

revoke all on public.chat_list from anon;
grant select on public.chat_list to authenticated;

-- ============================================================
-- 8) Realtime عن طريق Broadcast (مش postgres_changes)
--    كل محادثة ليها topic اسمه chat:<uuid>، والصلاحية متحكمة بـ RLS.
-- ============================================================

-- الرسائل بتتبعت على قناة المحادثة أول ما تتخزن
create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  -- إشارة بس: مفيش نص ولا محتوى في الـ payload.
  -- التطبيق بيعمل SELECT على الصف بنفسه، فـ RLS بتتطبق على كل قراءة،
  -- وأي حد اتشال من المحادثة مش بياخد حاجة حتى لو القناة مفتوحة عنده.
  perform realtime.send(
    jsonb_build_object(
      'chat_id', new.chat_id,
      'seq', new.seq,
      'event', tg_op
    ),
    'message_changed',
    'chat:' || new.chat_id::text,
    true
  );
  return null;
end;
$$;

-- ============================================================
-- 10) صلاحيات الدوال — كل دالة وكل صلاحية في مكان واحد
--
-- مهم: CREATE FUNCTION بيدي EXECUTE لـ PUBLIC تلقائيًا، فـ"revoke from anon"
-- لوحده مش كفاية. لازم نسحب من PUBLIC الأول، وبعدين ندي للدور اللي محتاجها.
-- ============================================================

-- دوال بتتستخدم جوه سياسات RLS — المسجّلين بس
revoke execute on function public.is_verified()            from public;
revoke execute on function public.is_chat_member(uuid) from public;
revoke execute on function public.chat_role(uuid)      from public;
revoke execute on function public.chat_can_write(uuid) from public;
revoke execute on function public.chat_is_admin(uuid)  from public;
grant  execute on function public.is_verified()            to authenticated;
grant  execute on function public.is_chat_member(uuid) to authenticated;
grant  execute on function public.chat_role(uuid)      to authenticated;
grant  execute on function public.chat_can_write(uuid) to authenticated;
grant  execute on function public.chat_is_admin(uuid)  to authenticated;

-- دوال التريجرات — محدش ينفّذها من برّه خالص
revoke execute on function public.tg_message_seq()          from public, anon, authenticated;
revoke execute on function public.tg_rate_limit_message()   from public, anon, authenticated;
revoke execute on function public.tg_guard_message_update() from public, anon, authenticated;
revoke execute on function public.tg_broadcast_message()    from public, anon, authenticated;
revoke execute on function public.tg_member_removed()       from public, anon, authenticated;
revoke execute on function public.tg_handle_new_user()      from public, anon, authenticated;

-- دوال بيكتب فيها التطبيق — المسجّلين بس
revoke execute on function public.create_direct_chat(uuid)          from public;
revoke execute on function public.create_group_chat(text, uuid[])   from public;
revoke execute on function public.add_chat_member(uuid, uuid)       from public;
revoke execute on function public.set_member_role(uuid, uuid, text) from public;
revoke execute on function public.remove_chat_member(uuid, uuid)    from public;
revoke execute on function public.claim_username(text, text)        from public;
revoke execute on function public.touch_last_seen()                 from public;
revoke execute on function public.register_device_token(text, text)  from public;
revoke execute on function public.unregister_device_token(text)       from public;

grant  execute on function public.create_direct_chat(uuid)          to authenticated;
grant  execute on function public.create_group_chat(text, uuid[])   to authenticated;
grant  execute on function public.add_chat_member(uuid, uuid)       to authenticated;
grant  execute on function public.set_member_role(uuid, uuid, text) to authenticated;
grant  execute on function public.remove_chat_member(uuid, uuid)    to authenticated;
grant  execute on function public.claim_username(text, text)        to authenticated;
grant  execute on function public.touch_last_seen()                 to authenticated;
grant  execute on function public.register_device_token(text, text)  to authenticated;
grant  execute on function public.unregister_device_token(text)       to authenticated;

-- نبضة النشاط — مفاتيح السيرفر بس، ومحدش من التطبيق
revoke execute on function public.keepalive(text) from public;
revoke execute on function public.keepalive(text) from anon, authenticated;
grant  execute on function public.keepalive(text) to service_role;

-- ============================================================
-- 11) جدولة النبضة (اختياري، مستحسن على GitHub Actions)
--
-- النشاط الحقيقي بييجي من التطبيق نفسه (touch_last_seen). الدالة دي مجرد
-- شبكة أمان لو محدش فتح التطبيق أسبوع.
--
-- لو pg_cron متاح في مشروعك (Database → Extensions → pg_cron):
--   select cron.schedule('keepalive', '0 */6 * * *', $$select public.keepalive('cron');$$);
--   select * from cron.job;
-- ============================================================

-- ============================================================
-- patch_002_hardening.sql
--
-- بيتشغّل بعد schema.sql وبعد patch_001_security.sql، بالترتيب ده.
-- آمن لو اشتغل أكتر من مرة: كله if not exists / create or replace /
-- drop policy if exists، ومفيش أي DROP TABLE أو DROP COLUMN.
--
-- ملاحظة عن realtime: مفيش هنا "alter table realtime.messages enable row
-- level security" — Supabase بتقول إن السطر ده بيفشل بـ "must be owner of
-- table messages" وبيوقف الـ transaction كلها، والـ RLS على الجدول ده
-- مفعّلة أصلًا.
-- ============================================================

-- ============================================================
-- 1) أعمدة جديدة على messages
-- ============================================================

-- الرد على رسالة. العمود لازم يكون موجود عشان الحماية اللي تحت تشتغل؛
-- لو patch_001 ضافه قبل كده، السطر ده مش بيعمل حاجة.
alter table public.messages
  add column if not exists reply_to uuid references public.messages (id) on delete set null;

-- العميل بيولّد الـ id ده قبل الإرسال، فلو النت قطع وأعاد المحاولة
-- السيرفر بيرفض التكرار بدل ما يخزّن الرسالة مرتين.
alter table public.messages
  add column if not exists client_msg_id uuid;

create unique index if not exists messages_sender_client_uidx
  on public.messages (sender_id, client_msg_id)
  where client_msg_id is not null;

-- بيانات الميديا (عرض/طول/مدة/حجم/نوع/مسار التخزين) — مش في content
alter table public.messages
  add column if not exists metadata jsonb not null default '{}'::jsonb;

-- ============================================================
-- 2) كتم المحادثة
-- ============================================================

alter table public.chat_members
  add column if not exists muted_until timestamptz;

-- آخر رسالة المستخدم قرأها في المحادثة. منها بنحسب غير المقروء
-- (chats.seq - last_read_seq) وإيصال القراءة، من غير صف لكل رسالة.
alter table public.chat_members
  add column if not exists last_read_seq bigint not null default 0;

-- المستخدم يقدر يغيّر عمود muted_until بتاعه هو بس (مفيش UI في النسخة دي،
-- بس العمود لازم يكون قابل للكتابة عشان دالة الإشعارات تلاقي حاجة تقراها).
revoke update on public.chat_members from authenticated;
grant  update (muted_until, last_read_seq) on public.chat_members to authenticated;

drop policy if exists chat_members_mute_self on public.chat_members;
create policy chat_members_mute_self on public.chat_members
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- ============================================================
-- 3) الحظر (blocked_users)
-- ============================================================

create table if not exists public.blocked_users (
  blocker_id uuid not null references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint blocked_users_not_self check (blocker_id <> blocked_id)
);

alter table public.blocked_users enable row level security;

revoke all on public.blocked_users from anon;
grant select, insert, delete on public.blocked_users to authenticated;

-- كل واحد بيشوف الحظر اللي هو عامله بس — مش اللي معمول عليه
drop policy if exists blocked_users_own on public.blocked_users;
create policy blocked_users_own on public.blocked_users
  for select to authenticated
  using (blocker_id = (select auth.uid()));

drop policy if exists blocked_users_add on public.blocked_users;
create policy blocked_users_add on public.blocked_users
  for insert to authenticated
  with check (blocker_id = (select auth.uid()));

drop policy if exists blocked_users_remove on public.blocked_users;
create policy blocked_users_remove on public.blocked_users
  for delete to authenticated
  using (blocker_id = (select auth.uid()));

-- ============================================================
-- 4) تريجر: مفيش رسالة في محادثة فردية لو فيه حظر في أي اتجاه
-- ============================================================

create or replace function public.tg_blocked_in_direct()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_type  text;
  v_other uuid;
begin
  select c.type into v_type from public.chats c where c.id = new.chat_id;
  if v_type is distinct from 'direct' then
    return new;
  end if;

  select m.user_id into v_other
    from public.chat_members m
   where m.chat_id = new.chat_id
     and m.user_id <> new.sender_id
   limit 1;

  if v_other is null then
    return new;
  end if;

  if exists (
    select 1 from public.blocked_users b
     where (b.blocker_id = new.sender_id and b.blocked_id = v_other)
        or (b.blocker_id = v_other and b.blocked_id = new.sender_id)
  ) then
    raise exception 'مش مسموح تبعت رسالة في المحادثة دي' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke execute on function public.tg_blocked_in_direct() from public, anon, authenticated;

drop trigger if exists messages_blocked_direct on public.messages;
create trigger messages_blocked_direct
  before insert on public.messages
  for each row execute function public.tg_blocked_in_direct();

-- ============================================================
-- 5) تريجر: أعمدة مش بتتغير بعد الإنشاء
--
-- تريجر تاني بدل ما نستبدل tg_guard_message_update: التريجرين بيشتغلوا
-- الاتنين قبل أي UPDATE، فمهما كان اللي في patch_001، الحماية دي مضمونة
-- ومش بتلغي أي حماية موجودة.
-- ============================================================

create or replace function public.tg_guard_immutable_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.chat_id       is distinct from old.chat_id
     or new.sender_id  is distinct from old.sender_id
     or new.seq        is distinct from old.seq
     or new.reply_to   is distinct from old.reply_to
     or new.client_msg_id is distinct from old.client_msg_id then
    raise exception 'chat_id / sender_id / seq / reply_to / client_msg_id مش قابلين للتعديل'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke execute on function public.tg_guard_immutable_message() from public, anon, authenticated;

drop trigger if exists messages_guard_immutable on public.messages;
create trigger messages_guard_immutable
  before update on public.messages
  for each row execute function public.tg_guard_immutable_message();

-- ============================================================
-- 6) صلاحيات الأعمدة الجديدة
--
-- الجدول متدي له grant على أعمدة محددة (عشان التطبيق ما يقدرش يكتب seq).
-- من غير السطر ده، أي insert فيه client_msg_id بيرجع
-- "permission denied for table messages" — وده مش RLS.
-- ============================================================

-- reply_to لازم يكون في القائمة، وإلا أي رد بيرجع permission denied.
-- أي عمود جديد بيتبعت من التطبيق لازم يتضاف هنا، وإلا الإرسال بيفشل بصمت.
grant insert (chat_id, sender_id, content, type, client_msg_id, metadata, reply_to)
  on public.messages to authenticated;

-- ============================================================
-- 7) قناة الريل تايم الخاصة: سياسة على realtime.messages
--
-- التريجر بيبعت على topic اسمه 'chat:<uuid>' بـ private = true.
-- من غير السياسة دي، الاشتراك بيترفض وكل الشات بيفضل ساكت.
-- ============================================================

-- بيحوّل topic القناة لـ uuid، وبيرجّع null لأي topic تاني أو لأي نص
-- مش uuid — عشان ما نعملش cast لنص جاي من العميل.
create or replace function public.realtime_topic_chat()
returns uuid
language plpgsql
stable
set search_path = public, pg_temp
as $$
declare
  v_topic text;
begin
  begin
    v_topic := realtime.topic();
  exception when others then
    -- لو الدالة مش متاحة لأي سبب، بنقرا الـ setting مباشرة
    v_topic := current_setting('realtime.topic', true);
  end;

  if v_topic is null or length(v_topic) < 41 or left(v_topic, 5) <> 'chat:' then
    return null;
  end if;

  return (substring(v_topic from 6))::uuid;
exception
  when others then
    return null;
end;
$$;

revoke execute on function public.realtime_topic_chat() from public, anon;
grant  execute on function public.realtime_topic_chat() to authenticated;

-- استقبال: الأعضاء بس، على topic المحادثة بتاعتهم بس.
-- مفيش سياسة insert للعميل: البث كله من التريجر (realtime.send) —
-- يعني مفيش أي طريقة للتطبيق يبعت على قناة حد تاني.
drop policy if exists chat_members_can_receive on realtime.messages;
create policy chat_members_can_receive
  on realtime.messages
  for select
  to authenticated
  using (
    realtime.messages.extension = 'broadcast'
    and public.is_chat_member(public.realtime_topic_chat())
  );


-- ============================================================
-- 8) إيصال القراءة: لما last_read_seq بيتقدم، بنبعت إشارة على القناة
--
-- البث بياخد رقم بس. الطرف التاني بيقارن seq رسايله بالرقم ده
-- ويعرض "تمت القراءة". مفيش صف لكل رسالة.
-- ============================================================

create or replace function public.tg_read_receipt()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.last_read_seq is distinct from old.last_read_seq then
    begin
      perform realtime.send(
        jsonb_build_object(
          'user_id', new.user_id,
          'chat_id', new.chat_id,
          'last_read_seq', new.last_read_seq
        ),
        'read_receipt',
        'chat:' || new.chat_id::text,
        true
      );
    exception when others then null;
    end;
  end if;
  return null;
end;
$$;

revoke execute on function public.tg_read_receipt() from public, anon, authenticated;

drop trigger if exists chat_members_read_receipt on public.chat_members;
create trigger chat_members_read_receipt
  after update of last_read_seq on public.chat_members
  for each row execute function public.tg_read_receipt();

-- ============================================================
-- خلاص. اللي بعده: إعدادات الـ Dashboard
--
-- Realtime → Settings → اقفل "Allow public access"، وإلا القنوات
-- الخاصة مش هتتفرض من الأصل.
-- ============================================================

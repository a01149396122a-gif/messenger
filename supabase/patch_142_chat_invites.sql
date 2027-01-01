-- patch_142_chat_invites.sql
-- رابط دعوة المجموعة: إنشاء/إلغاء/انضمام. NOT APPLIED — الملف بس،
-- للمراجعة والتطبيق من وكيل Supabase.
--
-- الشكل:
--   * `chat_invites`: صف لكل كود. الكود عشوائي ١٢٨-بت (32 hex من
--     gen_random_uuid)، مش قابل للتخمين، و`primary key` عليه.
--   * الكود الحيّ = `revoked_at is null` و(`expires_at is null` أو في
--     المستقبل). الإلغاء بيحط `revoked_at`، ومفيش حذف صفوف: الصفوف
--     القديمة مفيدة لو احتجنا نعرف مين عمل الكود.
--   * `chat_invite_peek(chat)` — المشرف بس، بترجّع الكود الحيّ أو null.
--     دي كمان «فحص وجود الميزة»: لو الدالة مش موجودة، الكلاينت بيعرف إن
--     الترحيل ما اتطبّقش ومابيعرضش بند «رابط الدعوة» خالص.
--   * `create_chat_invite(chat)` — المشرف بس. بيرجّع الكود الحيّ لو فيه،
--     وإلا بيعمل واحد جديد. مفيش أكتر من كود حيّ للمجموعة الواحدة.
--   * `revoke_chat_invite(chat)` — المشرف بس، بيلغي كل الأكواد الحيّة.
--   * `join_chat_by_invite(code)` — أي مستخدم مسجّل. بيرجّع معرّف المحادثة
--     (idempotent: لو عضو بالفعل بيرجّع نفس المعرّف من غير رسالة نظام).
--     محمي بمحاولات محدودة: ١٠ محاولات في ١٠ دقايق لكل مستخدم، والعدّاد
--     صفوف بتتقصّر تلقائيًا (مفيش cron).
--
-- الـRLS: القراءة المباشرة من الجدول للمشرفين بس، وكل الكتابة عبر الدوال
-- (security definer). مفيش عميل بيكتب صف في `chat_invites` بنفسه.
--
-- آمن يتشغّل أكتر من مرة: `if not exists` + `create or replace`.

begin;

-- ------------------------------------------------------------
-- ١) الجداول
-- ------------------------------------------------------------
create table if not exists public.chat_invites (
  code       text primary key,
  chat_id    uuid not null references public.chats (id) on delete cascade,
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  revoked_at timestamptz,
  expires_at timestamptz,
  constraint chat_invites_code_len check (char_length(code) between 8 and 64)
);

comment on table public.chat_invites is
  'أكواد دعوة المجموعات. الكود الحيّ = revoked_at is null وexpires_at '
  'في المستقبل (أو null). الإلغاء بيحط revoked_at، ومفيش حذف.';

-- كود حيّ واحد لكل مجموعة على الأكثر: الفهرس الجزئي بيمنع التكرار
-- وبيخدم استعلام «الكود الحيّ للمجموعة» في نفس الوقت.
create unique index if not exists chat_invites_live_per_chat_idx
  on public.chat_invites (chat_id)
  where revoked_at is null;

-- عدّاد محاولات الانضمام (rate limit). صفوف قصيرة العمر.
create table if not exists public.chat_invite_attempts (
  user_id      uuid not null references auth.users (id) on delete cascade,
  attempted_at timestamptz not null default now()
);

create index if not exists chat_invite_attempts_user_idx
  on public.chat_invite_attempts (user_id, attempted_at desc);

alter table public.chat_invites         enable row level security;
alter table public.chat_invite_attempts enable row level security;

-- القراءة المباشرة للمشرفين بس. مفيش سياسة كتابة: كل الكتابة من الدوال.
revoke all on public.chat_invites from anon, authenticated;
grant select on public.chat_invites to authenticated;

drop policy if exists chat_invites_admin_read on public.chat_invites;
create policy chat_invites_admin_read on public.chat_invites
  for select to authenticated
  using (public.chat_is_admin(chat_id));

-- العدّاد ممنوع على العميل تمامًا (الدوال بس بتلمسه).
revoke all on public.chat_invite_attempts from anon, authenticated;

-- ------------------------------------------------------------
-- ٢) رسالة النظام (نفس تعريف patch_107 / patch_137)
-- ------------------------------------------------------------
create or replace function public.post_group_system_message(
  p_chat  uuid,
  p_actor uuid,
  p_text  text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_chat is null or p_actor is null then
    return;
  end if;
  if coalesce(trim(p_text), '') = '' then
    return;
  end if;

  perform set_config('app.system_message', 'on', true);
  insert into public.messages (chat_id, sender_id, content, type)
  values (p_chat, p_actor, left(trim(p_text), 4000), 'system');
  perform set_config('app.system_message', 'off', true);
exception when others then
  perform set_config('app.system_message', 'off', true);
  raise warning 'group system message failed for chat %: %', p_chat, sqlerrm;
end;
$$;

revoke execute on function public.post_group_system_message(uuid, uuid, text)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- ٣) الكود الحيّ (وفحص وجود الميزة)
-- ------------------------------------------------------------
create or replace function public.chat_invite_peek(p_chat uuid)
returns text
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_code text;
begin
  if v_me is null then return null; end if;
  -- غير المشرف بيرجع null بدل ما يرمي: مفيش تسريب وجود/عدم وجود كود،
  -- والكلاينت بيعرض البند للمشرفين بس أصلًا.
  if not public.chat_is_admin(p_chat) then return null; end if;

  select i.code into v_code
    from public.chat_invites i
   where i.chat_id = p_chat
     and i.revoked_at is null
     and (i.expires_at is null or i.expires_at > now())
   limit 1;
  return v_code;
end;
$$;

revoke execute on function public.chat_invite_peek(uuid) from public, anon;
grant  execute on function public.chat_invite_peek(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) إنشاء / إلغاء
-- ------------------------------------------------------------
create or replace function public.create_chat_invite(p_chat uuid)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_type text;
  v_code text;
begin
  if v_me is null then raise exception 'not signed in'; end if;

  select c.type into v_type from public.chats c where c.id = p_chat for update;
  if v_type is null then raise exception 'chat not found'; end if;
  if v_type <> 'group' then raise exception 'groups only'; end if;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;

  -- كود حيّ موجود؟ بنرجّعه بدل ما نعمل واحد تاني (نفس الرابط اللي
  -- الأعضاء شايفينه، مش رابط جديد كل مرة).
  select i.code into v_code
    from public.chat_invites i
   where i.chat_id = p_chat
     and i.revoked_at is null
     and (i.expires_at is null or i.expires_at > now())
   limit 1;
  if v_code is not null then return v_code; end if;

  v_code := replace(gen_random_uuid()::text, '-', '');
  insert into public.chat_invites (code, chat_id, created_by)
  values (v_code, p_chat, v_me);
  return v_code;
end;
$$;

revoke execute on function public.create_chat_invite(uuid) from public, anon;
grant  execute on function public.create_chat_invite(uuid) to authenticated;

create or replace function public.revoke_chat_invite(p_chat uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.chat_is_admin(p_chat) then raise exception 'admins only'; end if;

  update public.chat_invites i
     set revoked_at = now()
   where i.chat_id = p_chat
     and i.revoked_at is null;
end;
$$;

revoke execute on function public.revoke_chat_invite(uuid) from public, anon;
grant  execute on function public.revoke_chat_invite(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٥) الانضمام بكود
-- ------------------------------------------------------------
create or replace function public.join_chat_by_invite(p_code text)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_code  text := lower(trim(coalesce(p_code, '')));
  v_chat  uuid;
  v_type  text;
  v_count int;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if v_code = '' then raise exception 'invite not found'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  -- rate limit: ١٠ محاولات في ١٠ دقايق. الصفوف الأقدم بتتشال في نفس
  -- النداء، فالجدول بيفضل صغير من غير cron.
  delete from public.chat_invite_attempts a
   where a.user_id = v_me
     and a.attempted_at < now() - interval '10 minutes';

  select count(*) into v_count
    from public.chat_invite_attempts a
   where a.user_id = v_me;
  if v_count >= 10 then raise exception 'too many attempts'; end if;

  insert into public.chat_invite_attempts (user_id) values (v_me);

  select i.chat_id into v_chat
    from public.chat_invites i
   where i.code = v_code
     and i.revoked_at is null
     and (i.expires_at is null or i.expires_at > now())
   limit 1;
  if v_chat is null then raise exception 'invite not found'; end if;

  select c.type into v_type from public.chats c where c.id = v_chat for update;
  if v_type is null then raise exception 'invite not found'; end if;

  -- عضو بالفعل؟ مفيش رسالة نظام ومفيش فشل: نفس الرابط بيتفتح عند
  -- العضو تاني وبيوصله لنفس المحادثة.
  if exists (
    select 1 from public.chat_members m
     where m.chat_id = v_chat and m.user_id = v_me
  ) then
    return v_chat;
  end if;

  select count(*) into v_count from public.chat_members m where m.chat_id = v_chat;
  if v_count >= 50 then raise exception 'chat is full'; end if;

  insert into public.chat_members (chat_id, user_id, role)
  values (v_chat, v_me, 'member');

  perform public.post_group_system_message(v_chat, v_me, 'انضم للمجموعة برابط الدعوة');

  return v_chat;
end;
$$;

revoke execute on function public.join_chat_by_invite(text) from public, anon;
grant  execute on function public.join_chat_by_invite(text) to authenticated;

commit;

-- ============================================================
-- للتحقق بعد التطبيق (قراءة بس):
--
--   -- ١) الجدول والدوال موجودين
--   select to_regclass('public.chat_invites') as invites,
--          to_regprocedure('public.join_chat_by_invite(text)') as join_fn;
--
--   -- ٢) مشرف بيعمل كود وبيقروا تاني
--   select public.create_chat_invite('<chat-uuid>'::uuid);
--   select public.chat_invite_peek('<chat-uuid>'::uuid);
--
--   -- ٣) عضو عادي: peek بترجّع null، والإلغاء بيرمي admins only
--   select public.chat_invite_peek('<chat-uuid>'::uuid);
--   select public.revoke_chat_invite('<chat-uuid>'::uuid);
--
--   -- ٤) الانضمام بكود ملغي بيرمي invite not found
--   select public.join_chat_by_invite('deadbeef');
-- ============================================================

-- ============================================================
-- patch_013_clear_and_star.sql
--
-- حاجتين: "مسح المحادثة عندي أنا" و"حفظ رسالة".
--
-- إضافي بالكامل: عمود جديد بديفولت 0، وجدول جديد، وسياسة قراءة
-- واحدة بتتستبدل بنفس شكلها + شرط واحد. مفيش صف موجود بيتلمس.
-- ============================================================


-- ============================================================
-- 1) مسح المحادثة — للي بيمسح بس
--
-- cleared_seq = آخر رقم رسالة كان موجود وقت المسح. الرسايل اللي
-- رقمها <= الرقم ده بتختفي من عند اللي مسح بس، ومحدش تاني بيتأثر.
-- ============================================================
alter table public.chat_members
  add column if not exists cleared_seq bigint not null default 0;

comment on column public.chat_members.cleared_seq is
  'آخر seq اتوجد وقت "مسح المحادثة". الرسايل الأقدم منه مخفية عن العضو ده بس.';

-- سياسة القراءة: نفس الشرط القديم + إن الرسالة أحدث من رقم المسح
drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (
    public.is_chat_member(chat_id)
    and seq > coalesce(
      (select cm.cleared_seq
         from public.chat_members cm
        where cm.chat_id = messages.chat_id
          and cm.user_id = (select auth.uid())),
      0
    )
  );

create or replace function public.clear_chat(p_chat uuid)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_seq bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  select seq into v_seq from public.chats where id = p_chat;
  v_seq := coalesce(v_seq, 0);

  update public.chat_members
     set cleared_seq = greatest(coalesce(cleared_seq, 0), v_seq)
   where chat_id = p_chat and user_id = v_me;

  return v_seq;
end;
$$;

revoke execute on function public.clear_chat(uuid) from public, anon;
grant  execute on function public.clear_chat(uuid) to authenticated;


-- ============================================================
-- 2) حفظ رسالة (نجمة)
--
-- جدول صغير: مين حفظ أنهي رسالة. القراءة لصاحبها بس.
-- ============================================================
create table if not exists public.message_stars (
  user_id    uuid not null references auth.users (id) on delete cascade,
  message_id uuid not null references public.messages (id) on delete cascade,
  starred_at timestamptz not null default now(),
  primary key (user_id, message_id)
);

create index if not exists message_stars_user_idx
  on public.message_stars (user_id, starred_at desc);

alter table public.message_stars enable row level security;

drop policy if exists message_stars_select_own on public.message_stars;
create policy message_stars_select_own on public.message_stars
  for select to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.message_stars from anon, authenticated;
grant select on public.message_stars to authenticated;

-- الحفظ والفك من الدوال، مش كتابة مباشرة — عشان نتحقق إن الرسالة
-- في محادثة العضو فعلاً، مش أي uuid يتبعت.
create or replace function public.star_message(p_message uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_chat uuid;
begin
  if v_me is null then raise exception 'not signed in'; end if;

  select chat_id into v_chat from public.messages where id = p_message;
  if v_chat is null then raise exception 'الرسالة مش موجودة'; end if;
  if not public.is_chat_member(v_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  insert into public.message_stars (user_id, message_id)
  values (v_me, p_message)
  on conflict (user_id, message_id) do nothing;
end;
$$;

create or replace function public.unstar_message(p_message uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  delete from public.message_stars
   where user_id = v_me and message_id = p_message;
end;
$$;

revoke execute on function public.star_message(uuid) from public, anon;
revoke execute on function public.unstar_message(uuid) from public, anon;
grant  execute on function public.star_message(uuid) to authenticated;
grant  execute on function public.unstar_message(uuid) to authenticated;

-- الرسايل المحفوظة مع نصها ومحادثتها، لصاحبها بس (security invoker).
create or replace function public.my_starred_messages()
returns table (
  message_id uuid,
  chat_id    uuid,
  content    text,
  type       text,
  sender_id  uuid,
  seq        bigint,
  created_at timestamptz,
  starred_at timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select s.message_id, m.chat_id, m.content, m.type, m.sender_id, m.seq, m.created_at, s.starred_at
    from public.message_stars s
    join public.messages m on m.id = s.message_id
   where s.user_id = (select auth.uid())
     and m.deleted_at is null
   order by s.starred_at desc;
$$;

revoke execute on function public.my_starred_messages() from public, anon;
grant  execute on function public.my_starred_messages() to authenticated;


-- ============================================================
-- للتأكد بعد التطبيق:
--   select column_name from information_schema.columns
--    where table_name = 'chat_members' and column_name = 'cleared_seq';
--   select count(*) from public.message_stars;
--   select public.clear_chat((select chat_id from public.chat_members
--                              where user_id = auth.uid() limit 1));
-- ============================================================

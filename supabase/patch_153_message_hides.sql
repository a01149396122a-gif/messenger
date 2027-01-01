-- ============================================================
--  patch_153 — «حذف عندي» بقت بتخفي عند اللي داس بس
-- ============================================================
-- المشكلة: `public.delete_my_messages(p_ids)` (النسخة القديمة) كانت بتعمل
-- `update public.messages set deleted_at = now()` — يعني «حذف عندي» كانت
-- بتحذف الرسالة للطرفين: صف واحد مشترك، مفيش نسخة لكل مستخدم. اللي داس
-- «حذف عندي» كان بيمسح رسالته من عند التاني كمان، ونفس أثر «حذف للجميع».
--
-- الحل: جدول إخفاء لكل مستخدم (`message_hides`). «حذف عندي» بتعمل صف هناك
-- بس، ومفيش أي كتابة على `messages`. القراءة بتستثني الصفوف المخفية عن
-- صاحبها في سياسة `messages_select_member` — فمفيش أي استعلام في الكلاينت
-- محتاج يتغيّر.
--
-- «حذف للجميع» زي ما هو: الكلاينت بيكتب `deleted_at` مباشرة على الرسالة،
-- والسياسة `messages_update_own` + تريجر `tg_guard_message_update` بيتعاملوا
-- معاها. الباتش ده مش بيلمس المسار ده.
--
-- التراجع: patch_153_message_hides_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) جدول الإخفاء
-- ------------------------------------------------------------
create table if not exists public.message_hides (
  user_id    uuid not null references auth.users (id) on delete cascade,
  message_id uuid not null references public.messages (id) on delete cascade,
  hidden_at  timestamptz not null default now(),
  primary key (user_id, message_id)
);

comment on table public.message_hides is
  '«حذف عندي»: صف = رسالة مخفية عن مستخدم واحد. مفيش أي أثر على messages، '
  'والرسالة بتفضل ظاهرة لباقي أعضاء المحادثة.';

create index if not exists message_hides_message_idx
  on public.message_hides (message_id);

alter table public.message_hides enable row level security;

grant select, insert, delete on public.message_hides to authenticated;
revoke all on public.message_hides from anon;

drop policy if exists message_hides_select_own on public.message_hides;
create policy message_hides_select_own on public.message_hides
  for select to authenticated
  using (user_id = (select auth.uid()));

-- سياسة الإدراج: صفوفك إنت بس. فحص العضوية في الدالة (الكاتب الوحيد
-- للجدول)، مش في السياسة: أي subquery على messages جوه سياسة على
-- message_hides بيدخل في recursion مع سياسة قراءة messages اللي بتقرا
-- message_hides (البوستجرس بيرمي 42P17).
drop policy if exists message_hides_insert_own on public.message_hides;
drop policy if exists message_hides_insert_member on public.message_hides;
create policy message_hides_insert_own on public.message_hides
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists message_hides_delete_own on public.message_hides;
create policy message_hides_delete_own on public.message_hides
  for delete to authenticated
  using (user_id = (select auth.uid()));

-- ------------------------------------------------------------
-- ٢) الدالة: بتضيف صفوف في message_hides بس
-- ------------------------------------------------------------
-- نفس الشكل القديم بالظبط (security definer، search_path فاضي، فحص
-- الحساب المسموح، حد ١-٢٠٠ معرّف، ونفس مفتاح الـrate limit) — الفرق إن
-- العملية بقت insert في جدول الإخفاء بدل update على messages.
--
-- العضوية: `public.is_chat_member(m.chat_id)` — نفس الفحص اللي السياسات
-- بتستخدمه، فمستحيل حد يخفي رسالة في محادثة مش عضو فيها.
create or replace function public.delete_my_messages(p_ids uuid[])
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_n  int;
begin
  if v_me is null then
    raise exception 'not signed in';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;
  if p_ids is null then
    return 0;
  end if;
  if array_length(p_ids, 1) is null
     or array_length(p_ids, 1) < 1
     or array_length(p_ids, 1) > 200 then
    raise exception 'between 1 and 200 ids at a time';
  end if;
  if not private.bump_rate('bulkdel:' || v_me::text, 30, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  with targets as (
    select distinct m.id
      from public.messages m
     where m.id = any(p_ids)
       and public.is_chat_member(m.chat_id)
  ), ins as (
    insert into public.message_hides (user_id, message_id)
    select v_me, t.id
      from targets t
    on conflict (user_id, message_id) do nothing
    returning 1
  )
  select count(*) into v_n from ins;

  return v_n;
end;
$$;

revoke all on function public.delete_my_messages(uuid[]) from public;
grant execute on function public.delete_my_messages(uuid[]) to authenticated;

-- ------------------------------------------------------------
-- ٣) سياسة القراءة: نفس التعريف الحالي + استثناء المخفي
-- ------------------------------------------------------------
-- التعريف الحالي (patch_151) بالحرف:
--   public.is_chat_member(chat_id)
--   and (expires_at is null or expires_at > now())
--   and seq > coalesce((select cm.cleared_seq from chat_members cm
--                        where cm.chat_id = messages.chat_id
--                          and cm.user_id = (select auth.uid())), 0)
-- الشرطين دول زي ما هما، وبيتضاف عليهم شرط الإخفاء.
drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (
    public.is_chat_member(chat_id)
    and (expires_at is null or expires_at > now())
    and seq > coalesce(
      (select cm.cleared_seq
         from public.chat_members cm
        where cm.chat_id = messages.chat_id
          and cm.user_id = (select auth.uid())),
      0
    )
    and not exists (
      select 1
        from public.message_hides h
       where h.message_id = messages.id
         and h.user_id = (select auth.uid())
    )
  );

commit;

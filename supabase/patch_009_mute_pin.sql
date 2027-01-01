-- ============================================================
-- patch_009_mute_pin.sql
--
-- كتم محادثة وتثبيتها في القائمة.
--
-- إضافي بالكامل: عمودين جداد على chat_members بديفولت null/false،
-- مفيش صف موجود بيتلمس، ومفيش عمود قديم بيتغير.
-- الـ view chat_list مش بتتلمس — العميل بيقرا الحالتين من chat_members
-- مباشرة (الـ RLS بتسمح للأعضاء بقراءة صفوفهم).
-- ============================================================


-- ------------------------------------------------------------
-- 1) الأعمدة
--
-- muted_until = null معناها مش مكتوم. تاريخ في المستقبل = مكتوم
-- لحد التاريخ ده. التاريخ اللي عدّى معناه الكتم خلص لوحده، فمفيش
-- أي حاجة محتاجة تتنضف.
--
-- pinned_at = null معناها مش مثبّت، والتاريخ هو وقت التثبيت عشان
-- الترتيب يبقى ثابت مش عشوائي.
-- ------------------------------------------------------------
alter table public.chat_members
  add column if not exists muted_until timestamptz;

alter table public.chat_members
  add column if not exists pinned_at timestamptz;

comment on column public.chat_members.muted_until is
  'آخر لحظة الكتم شغال فيها. null = مش مكتوم.';
comment on column public.chat_members.pinned_at is
  'وقت التثبيت. null = مش مثبّت.';


-- ------------------------------------------------------------
-- 2) كتم المحادثة — لنفسي بس
--
-- p_until = null بيلغي الكتم. مفيش طريقة تكتم محادثة حد تاني،
-- لأن التحديث على صفك انت بس.
-- ------------------------------------------------------------
create or replace function public.set_chat_mute(p_chat uuid, p_until timestamptz)
returns timestamptz
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_out timestamptz;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  update public.chat_members
     set muted_until = case
           when p_until is null then null
           -- سقف سنة: كتم أبدي مش حاجة بنسمح بيها من غير ما نفكر
           else least(greatest(p_until, now()), now() + interval '365 days')
         end
   where chat_id = p_chat and user_id = v_me
  returning muted_until into v_out;

  return v_out;
end;
$$;

revoke execute on function public.set_chat_mute(uuid, timestamptz) from public, anon;
grant  execute on function public.set_chat_mute(uuid, timestamptz) to authenticated;


-- ------------------------------------------------------------
-- 3) تثبيت المحادثة — لنفسي بس
-- ------------------------------------------------------------
create or replace function public.set_chat_pin(p_chat uuid, p_pinned boolean)
returns timestamptz
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_out timestamptz;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  update public.chat_members
     set pinned_at = case when coalesce(p_pinned, false) then now() else null end
   where chat_id = p_chat and user_id = v_me
  returning pinned_at into v_out;

  return v_out;
end;
$$;

revoke execute on function public.set_chat_pin(uuid, boolean) from public, anon;
grant  execute on function public.set_chat_pin(uuid, boolean) to authenticated;


-- ------------------------------------------------------------
-- 4) قراءة حالة الكتم والتثبيت لكل محادثاتي في سؤال واحد
--
-- security invoker: الـ RLS بتاعت chat_members بتتطبق عادي، يعني
-- الدالة مش بتكشف صفوف حد تاني.
-- ------------------------------------------------------------
create or replace function public.my_chat_flags()
returns table (chat_id uuid, muted_until timestamptz, pinned_at timestamptz)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select cm.chat_id, cm.muted_until, cm.pinned_at
    from public.chat_members cm
   where cm.user_id = (select auth.uid());
$$;

revoke execute on function public.my_chat_flags() from public, anon;
grant  execute on function public.my_chat_flags() to authenticated;


-- ============================================================
-- خلاص.
--
-- للتأكد بعد التطبيق:
--   select column_name, data_type, is_nullable
--     from information_schema.columns
--    where table_name = 'chat_members'
--      and column_name in ('muted_until', 'pinned_at');
--
--   select * from public.my_chat_flags() limit 5;
-- ============================================================

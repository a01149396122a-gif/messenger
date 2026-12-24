-- patch_135_privacy_groups_add.sql
--
-- «مين يقدر يضيفني للمجموعات» — العمود والفحص.
--
-- المشكلة: واتساب فيها الإعداد ده، وإحنا مفيش عمود ليه ولا فحص على السيرفر،
-- فأي حد كان يقدر يضيف أي حد لأي جروب من غير إذنه.
--
-- الإصلاح:
--   1. عمود `privacy_settings.groups_add` (everyone / contacts / nobody،
--      افتراضي everyone — يعني السلوك الحالي مايتغيّرش لحد ما المستخدم يختار).
--   2. دالة `can_add_to_group(p_target, p_adder)` — مصدر واحد للقرار.
--   3. `add_chat_member` بترفض لما الإعداد يمنع.
--   4. `create_group_chat` بتتخطى الأعضاء اللي إعدادهم يمنع (زي واتساب:
--      العضو مايتضافش، والجروب بيكمل بالباقي).
--
-- آمن يتشغّل أكتر من مرة (add column if not exists + create or replace).

begin;

alter table public.privacy_settings
  add column if not exists groups_add text not null default 'everyone';

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'privacy_settings_groups_add_check'
  ) then
    alter table public.privacy_settings
      add constraint privacy_settings_groups_add_check
      check (groups_add in ('everyone', 'contacts', 'nobody'));
  end if;
end;
$$;

grant update (groups_add) on public.privacy_settings to authenticated;

-- قرار واحد: هل [p_adder] يقدر يضيف [p_target] لمجموعة؟
create or replace function public.can_add_to_group(p_target uuid, p_adder uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_audience text;
begin
  if p_target is null or p_adder is null then return false; end if;
  if p_target = p_adder then return true; end if;
  -- الحظر في أي اتجاه بيمنع الإضافة
  if exists (
    select 1 from public.blocked_users b
     where (b.blocker_id = p_target and b.blocked_id = p_adder)
        or (b.blocker_id = p_adder and b.blocked_id = p_target)
  ) then
    return false;
  end if;

  select groups_add into v_audience
    from public.privacy_settings where user_id = p_target;
  -- مفيش صف تفضيل = everyone (نفس افتراضي العمود)
  if v_audience is null then return true; end if;

  return case v_audience
    when 'everyone' then true
    when 'contacts' then exists (
      select 1 from public.privacy_contacts c
       where c.owner_id = p_target and c.contact_id = p_adder
    )
    else false
  end;
end;
$$;

revoke all on function public.can_add_to_group(uuid, uuid) from public, anon;
grant execute on function public.can_add_to_group(uuid, uuid) to authenticated;

-- إضافة عضو: نفس الدالة القديمة + بوابة واحدة في الآخر.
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

  -- «مين يقدر يضيفني للمجموعات»: اللي إعداده «محدش» مايتضافش،
  -- و«أصحابي» بيمنع اللي مش في قايمة جهات اتصاله.
  if not public.can_add_to_group(p_user, (select auth.uid())) then
    raise exception 'العضو ده مش بيقبل يضاف لمجموعات'
      using errcode = '42501';
  end if;

  if (select count(*) from public.chat_members where chat_id = p_chat) >= 250 then
    raise exception 'chat is full';
  end if;
  insert into public.chat_members (chat_id, user_id, role)
  values (p_chat, p_user, 'member')
  on conflict do nothing;
end;
$$;

-- إنشاء جروب: الأعضاء اللي إعدادهم يمنع الإضافة بيتخطّوا (زي واتساب)،
-- والجروب بيكمل بالباقي. لو مفيش حد فاضل، الإضافة كلها بتفشل.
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

  -- اللي إعداد «من يضيفني» عنده يمنع الإضافة بيتشال من القايمة
  select coalesce(array_agg(m.id), '{}')
    into v_list
    from unnest(v_list) as m(id)
   where public.can_add_to_group(m.id, v_me);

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

commit;

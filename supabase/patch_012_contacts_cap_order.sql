-- ============================================================
--  patch_012_contacts_cap_order.sql
--
--  تصحيح صغير على match_contacts (patch_011):
--  الحد الأقصى 500 بصمة كان بيتطبّق على صفوف مش مرتبة، فالبصمات
--  اللي بتتحسب واللي بتتشال كان عشوائي. بنضيف order by h قبل الـ limit
--  عشان القص يبقى ثابت ومتكرر بنفس النتيجة.
--
--  إضافي: create or replace لدالة واحدة، مفيش أي تغيير تاني.
-- ============================================================

create or replace function public.match_contacts(p_hashes text[])
returns table (
  user_id      uuid,
  username     text,
  display_name text,
  phone_hash   text
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
  v_list text[];
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;

  -- تنضيف وتقصير: شكل صحيح بس، وبحد أقصى 500 بصمة،
  -- والقص بقى على ترتيب ثابت (order by h) مش على ترتيب عشوائي.
  select array_agg(h order by h) into v_list
    from (
      select distinct lower(trim(x)) as h
        from unnest(coalesce(p_hashes, array[]::text[])) as x
       where lower(trim(x)) ~ '^[0-9a-f]{64}$'
       order by 1
       limit 500
    ) s;

  if v_list is null or array_length(v_list, 1) is null then
    return;
  end if;

  return query
    select p.id, p.username, p.display_name, p.phone_hash
      from public.profiles p
     where p.phone_hash = any (v_list)
       and p.id <> v_me
       and p.onboarded = true;
end;
$$;

revoke execute on function public.match_contacts(text[]) from public, anon;
grant  execute on function public.match_contacts(text[]) to authenticated;

-- patch_016_signup_errors.sql
-- Signup with a missing or taken username returned raw Postgres text:
--   23502 null value in column "username" of relation "profiles"
--   23505 duplicate key value violates unique constraint "profiles_username_key"
-- This turns both into a clear Arabic message and adds a pre-check the client can
-- call before it even asks GoTrue, so the app can show a proper validation error.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_username text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')), '');
  v_display  text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), '');
begin
  if v_username is null then
    raise exception 'اسم المستخدم مطلوب' using errcode = 'P0001';
  end if;

  begin
    insert into public.profiles (id, username, display_name)
    values (new.id, lower(v_username), coalesce(v_display, v_username));
  exception
    when unique_violation then
      raise exception 'الاسم محجوز، اختار غيره' using errcode = 'P0001';
  end;

  return new;
end;
$$;

create or replace function public.username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(btrim(p_username), '') <> ''
     and not exists (
           select 1 from public.profiles
            where username = lower(btrim(p_username))
         );
$$;

revoke execute on function public.username_available(text) from public;
grant  execute on function public.username_available(text) to anon, authenticated;

-- patch_019_phone_hash_pepper.sql
-- Security fix: profiles.phone_hash held an unsalted client-side SHA-256 of the phone
-- number, readable by every authenticated user through profiles_select, and reversible
-- in seconds for Egyptian numbers. Matching also returned other users' raw hashes.
--
-- After this patch:
--   * no user-visible table holds a phone hash: profiles.phone_hash is emptied and stays empty,
--   * hashes live in private.phone_hashes, keyed with a server-side pepper kept in private.app_secrets,
--   * set_my_phone_hash() peppers before storing and never writes profiles,
--   * match_contacts() peppers the incoming hashes, compares inside the private table, and
--     returns the CALLER'S OWN input hash for each match, so the client contract is unchanged
--     while nothing reversible leaves the database.

create extension if not exists pgcrypto;

create table if not exists private.app_secrets (
  k          text primary key,
  v          text not null,
  created_at timestamptz not null default now()
);

insert into private.app_secrets (k, v)
select 'phone_hash_pepper', encode(gen_random_bytes(32), 'hex')
where not exists (select 1 from private.app_secrets where k = 'phone_hash_pepper');

create table if not exists private.phone_hashes (
  user_id   uuid primary key references auth.users (id) on delete cascade,
  peppered  text not null unique,
  updated_at timestamptz not null default now()
);

alter table private.phone_hashes enable row level security;
alter table private.app_secrets enable row level security;
revoke all on private.phone_hashes  from anon, authenticated;
revoke all on private.app_secrets   from anon, authenticated;

-- migrate whatever is in profiles today, then empty the column
insert into private.phone_hashes (user_id, peppered)
select p.id,
       encode(hmac(p.phone_hash, s.v, 'sha256'), 'hex')
  from public.profiles p
 cross join private.app_secrets s
 where s.k = 'phone_hash_pepper'
   and p.phone_hash is not null
on conflict (user_id) do update set peppered = excluded.peppered, updated_at = now();

update public.profiles set phone_hash = null where phone_hash is not null;

create or replace function public.set_my_phone_hash(p_hash text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me     uuid := (select auth.uid());
  v_hash   text := lower(btrim(coalesce(p_hash, '')));
  v_pepper text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;
  if v_hash !~ '^[0-9a-f]{64}$' then raise exception 'صيغة البصمة غلط'; end if;

  select v into v_pepper from private.app_secrets where k = 'phone_hash_pepper';
  if v_pepper is null then raise exception 'server pepper missing'; end if;

  insert into private.phone_hashes (user_id, peppered, updated_at)
  values (v_me, encode(hmac(v_hash, v_pepper, 'sha256'), 'hex'), now())
  on conflict (user_id) do update
    set peppered = excluded.peppered, updated_at = now();

  -- the public column is never written again
  update public.profiles set phone_hash = null where id = v_me and phone_hash is not null;
end;
$$;

create or replace function public.clear_my_phone_hash()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  delete from private.phone_hashes where user_id = v_me;
end;
$$;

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
  v_me     uuid := (select auth.uid());
  v_pepper text;
  v_list   text[];
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  select array_agg(distinct h) into v_list
    from (
      select lower(trim(x)) as h
        from unnest(coalesce(p_hashes, array[]::text[])) as x
       where lower(trim(x)) ~ '^[0-9a-f]{64}$'
       limit 500
    ) s;

  if v_list is null or array_length(v_list, 1) is null then
    return;
  end if;

  select v into v_pepper from private.app_secrets where k = 'phone_hash_pepper';
  if v_pepper is null then raise exception 'server pepper missing'; end if;

  return query
    select p.id,
           p.username,
           p.display_name,
           h.client_hash          -- the caller's own input, never a stored value
      from private.phone_hashes ph
      join public.profiles p on p.id = ph.user_id
      cross join lateral (
        select x as client_hash
          from unnest(v_list) as x
         where encode(hmac(x, v_pepper, 'sha256'), 'hex') = ph.peppered
      ) h
     where p.id <> v_me
       and p.onboarded = true
     order by h.client_hash;
end;
$$;

revoke execute on function public.set_my_phone_hash(text)  from public, anon;
revoke execute on function public.clear_my_phone_hash()    from public, anon;
revoke execute on function public.match_contacts(text[])   from public, anon;
grant  execute on function public.set_my_phone_hash(text)  to authenticated;
grant  execute on function public.clear_my_phone_hash()    to authenticated;
grant  execute on function public.match_contacts(text[])   to authenticated;

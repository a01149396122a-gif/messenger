-- rollback لـ patch_095_device_identity.sql
-- بيرجّع device_tokens والتسجيل للشكل اللي كان قبل الباتش بالحرف.
-- ملاحظة: التوكنات اللي اتشالت بالباتش مابتترجعش، والصفوف اللي اتدمجت
-- (صف واحد لكل جهاز) بتفضل مدموجة — الرجوع بيمنع التكرار الجديد بس.

select cron.unschedule('prune-device-tokens');
drop function if exists public.prune_device_tokens();

drop function if exists public.register_device_token(text, text, boolean, text);
drop function if exists public.register_device_token(text, text);

-- النسخة الأصلية اللي التطبيق بيناديها (٣ باراميتر)
create or replace function public.register_device_token(p_token text, p_platform text default 'android'::text, p_supports_inline_reply boolean default false)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_me    uuid := (select auth.uid());
  v_token text := trim(coalesce(p_token, ''));
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if length(v_token) < 20 then raise exception 'token غير صالح'; end if;

  delete from public.device_tokens
   where token = v_token and user_id <> v_me;

  insert into public.device_tokens
         (user_id, token, platform, supports_inline_reply, updated_at)
  values (v_me, v_token, coalesce(nullif(trim(p_platform), ''), 'android'),
          coalesce(p_supports_inline_reply, false), now())
  on conflict (user_id, token) do update
    set platform              = excluded.platform,
        supports_inline_reply = excluded.supports_inline_reply,
        updated_at            = now();
end;
$function$;

-- والنسخة القديمة (٢ باراميتر) اللي فيها سقف ٥
create or replace function public.register_device_token(p_token text, p_platform text default 'android'::text)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not private.bump_rate('devtok:' || v_me::text, 20, interval '1 hour') then
    raise exception 'too many requests' using errcode = '53400';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'bad token';
  end if;

  delete from public.device_tokens where token = p_token and user_id <> v_me;

  insert into public.device_tokens (user_id, token, platform)
  values (v_me, p_token, left(coalesce(p_platform, 'android'), 20))
  on conflict (user_id, token) do update set updated_at = now();

  delete from public.device_tokens
  where user_id = v_me
    and token in (
      select token from public.device_tokens
       where user_id = v_me
       order by updated_at desc
       offset 5
    );
end;
$function$;

drop index if exists public.device_tokens_user_device_uidx;
alter table public.device_tokens drop column if exists device_id;
alter table public.device_tokens drop column if exists created_at;

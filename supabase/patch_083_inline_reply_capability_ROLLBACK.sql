-- رجوع patch_083: نرجّع الدالة القديمة ونشيل العمود.
drop function if exists public.register_device_token(text, text, boolean);

create or replace function public.register_device_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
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
$$;

alter table public.device_tokens drop column if exists supports_inline_reply;

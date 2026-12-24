-- رجوع patch_133 — الأجهزة المرتبطة (v1)
-- ملاحظة: الاسم اللي اتخزن في device_name بيتشال مع العمود.

drop function if exists public.revoke_device(text);
drop function if exists public.list_my_devices();

drop function if exists public.register_device_token(text, text, boolean, text, text);

-- نرجّع نسخة ٤ باراميتر زي patch_095 بالظبط
create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android',
  p_supports_inline_reply boolean default false,
  p_device_id text default null
)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_me     uuid := (select auth.uid());
  v_token  text := trim(coalesce(p_token, ''));
  v_device text := nullif(trim(coalesce(p_device_id, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if length(v_token) < 20 then raise exception 'token غير صالح'; end if;

  delete from public.device_tokens
   where token = v_token and user_id <> v_me;

  if v_device is not null then
    delete from public.device_tokens
     where user_id = v_me and device_id = v_device and token <> v_token;
  end if;

  insert into public.device_tokens
         (user_id, token, platform, supports_inline_reply, device_id, updated_at)
  values (v_me, v_token, coalesce(nullif(trim(p_platform), ''), 'android'),
          coalesce(p_supports_inline_reply, false), v_device, now())
  on conflict (user_id, token) do update
    set platform              = excluded.platform,
        supports_inline_reply = excluded.supports_inline_reply,
        device_id             = coalesce(excluded.device_id, public.device_tokens.device_id),
        updated_at            = now();
end;
$$;

revoke all on function public.register_device_token(text, text, boolean, text) from public;
grant execute on function public.register_device_token(text, text, boolean, text) to authenticated;

alter table public.device_tokens drop column if exists device_name;

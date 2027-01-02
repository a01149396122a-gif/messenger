-- ============================================================
--  رجوع patch_215 — وضع التنبيه لكل جهاز
-- ============================================================
-- بيرجّع `register_device_token` لنسخة patch_133 (من غير p_alert_mode)
-- وبيشيل العمود. **العمود بيتشال بعد الدالة**: الدالة القديمة مش بتكتب فيه.
--
-- بعد الرجوع، الأعميل اللي لسه بيبعت `p_alert_mode` هياخد خطأ من PostgREST
-- (باراميتر مش معروف) — يعني الرجوع لازم يكون معاه رجوع العميل، أو يتساب
-- العمود موجود والقيمة بتتجاهل (الأبسط: تسيب العمود).
-- ============================================================

begin;

drop function if exists public.register_device_token(text, text, boolean, text, text, text);
drop function if exists public.register_device_token(text, text, boolean, text, text);

create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android',
  p_supports_inline_reply boolean default false,
  p_device_id text default null,
  p_device_name text default null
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
  v_name   text := nullif(trim(coalesce(p_device_name, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if length(v_token) < 20 then raise exception 'token غير صالح'; end if;
  if v_device is not null and (length(v_device) < 8 or length(v_device) > 128) then
    raise exception 'device id غير صالح';
  end if;
  if v_name is not null and length(v_name) > 64 then
    v_name := left(v_name, 64);
  end if;

  delete from public.device_tokens
   where token = v_token and user_id <> v_me;

  if v_device is not null then
    delete from public.device_tokens
     where user_id = v_me and device_id = v_device and token <> v_token;
  end if;

  insert into public.device_tokens
         (user_id, token, platform, supports_inline_reply, device_id,
          device_name, updated_at)
  values (v_me, v_token, coalesce(nullif(trim(p_platform), ''), 'android'),
          coalesce(p_supports_inline_reply, false), v_device, v_name, now())
  on conflict (user_id, token) do update
    set platform              = excluded.platform,
        supports_inline_reply = excluded.supports_inline_reply,
        device_id             = coalesce(excluded.device_id, public.device_tokens.device_id),
        device_name           = coalesce(excluded.device_name, public.device_tokens.device_name),
        updated_at            = now();

  delete from public.device_tokens
   where user_id = v_me
     and token in (
       select token from public.device_tokens
        where user_id = v_me
        order by updated_at desc
        offset 10
     );
end;
$$;

revoke all on function public.register_device_token(text, text, boolean, text, text) from public;
grant execute on function public.register_device_token(text, text, boolean, text, text) to authenticated;

alter table public.device_tokens drop constraint if exists device_tokens_alert_mode_chk;
alter table public.device_tokens drop column if exists alert_mode;

commit;

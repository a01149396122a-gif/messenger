-- ============================================================
--  patch_095 — جهاز واحد = إشعار واحد
--
--  المشكلة (مقاسة على القاعدة الحية 2026-12-21):
--  حساب calltest1 عنده 9 صفوف في device_tokens من 9 تنصيبات في يوم واحد،
--  والدالة push بتبعت لكل صف: {"sent":9,"dead":0}. يعني "sent" بيعدّ
--  توكنات مش أجهزة، والتوكنات القديمة بتفضل مقبولة عند جوجل بعد ما
--  الجهاز اللي أنشأها يختفي، فمفيش حاجة بتنضّفها.
--  السبب: نسخة register_device_token اللي التطبيق بيناديها (٣ باراميتر)
--  ماعندهاش لا سقف ولا تنظيف، ونسخة الـ٢ باراميتر (اللي فيها سقف ٥)
--  مش هي اللي بتتنفذ.
--
--  الحل:
--  1) عمود device_id (معرّف تنصيب ثابت، التطبيق بيولّده مرة ويحفظه).
--  2) فريد (user_id, device_id): نفس الجهاز مايقدرش ياخد صفّين.
--  3) register_device_token بقت تمسح صف نفس الجهاز القديم لما التوكن يتغيّر،
--     وسقف احتياطي ١٠ صفوف لكل مستخدم.
--  4) prune_device_tokens: تمسح أي توكن ماحدّثهوش صاحبه ٣٠ يوم، وبتتشغّل
--     يوميًا بالـpg_cron.
--  5) الدالة push تجمّع بالجهاز (device_id) وتاخد أحدث توكن لكل جهاز.
--
--  الرجوع: patch_095_rollback.sql
-- ============================================================

alter table public.device_tokens
  add column if not exists device_id text,
  add column if not exists created_at timestamptz not null default now();

-- صف واحد لكل جهاز. الصفوف القديمة (بدون device_id) تفضل زي ما هي لحد ما
-- تنضّف بـprune_device_tokens.
create unique index if not exists device_tokens_user_device_uidx
  on public.device_tokens (user_id, device_id)
  where device_id is not null;

-- ===== التسجيل: التوكن الجديد بيستبدل القديم لنفس الجهاز =====
drop function if exists public.register_device_token(text, text, boolean);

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
  if v_device is not null and (length(v_device) < 8 or length(v_device) > 128) then
    raise exception 'device id غير صالح';
  end if;

  -- التوكن الواحد مابيتبعش أكتر من حساب
  delete from public.device_tokens
   where token = v_token and user_id <> v_me;

  -- نفس الجهاز بتوكن جديد: الصف القديم بيتشال بدل ما يتراكم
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

  -- سقف احتياطي: أحدث ١٠ صفوف لكل مستخدم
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

-- توافق مع النسخ القديمة المتسطبة اللي بتنادي بالـ٢ باراميتر
create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android'
)
returns void
language sql
security definer
set search_path to 'public', 'pg_temp'
as $$
  select public.register_device_token(p_token, p_platform, false, null);
$$;

revoke all on function public.register_device_token(text, text, boolean, text) from public;
grant execute on function public.register_device_token(text, text, boolean, text) to authenticated;
revoke all on function public.register_device_token(text, text) from public;
grant execute on function public.register_device_token(text, text) to authenticated;

-- ===== التنظيف: توكن ماحدّثهوش صاحبه ٣٠ يوم =====
create or replace function public.prune_device_tokens()
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_deleted integer;
begin
  delete from public.device_tokens
   where updated_at < now() - interval '30 days';
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.prune_device_tokens() from public;

-- مرة واحدة في اليوم، ٣:١٧ صباحًا
select cron.schedule('prune-device-tokens', '17 3 * * *', $$select public.prune_device_tokens()$$);

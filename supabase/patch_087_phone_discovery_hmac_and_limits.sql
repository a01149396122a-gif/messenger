-- patch_087_phone_discovery_hmac_and_limits.sql
--
-- إصلاح + تقفيل مسار اكتشاف الأصحاب من الأرقام.
--
-- المشكلة الحقيقية اللي الديباج كشفها على قاعدة البيانات الحالية:
--   select public.match_contacts(array['<64 hex>']);
--   -- ERROR 42883: function hmac(text, text, unknown) does not exist
-- أي نداء مطابقة بيرمي خطأ، يعني المطابقة **واقفة لكل المستخدمين** دلوقتي،
-- ومحدش بيقدر يتأكد إن بصمة رقمه متخزنة صح. السبب إن patch_019 بيعمل
--   create extension if not exists pgcrypto;
-- وعلى Supabase الـ pgcrypto بيتعمل جوه سكيما `extensions`، فالـ
-- `if not exists` بيعدّي من غير ما يعمل حاجة، وhmac() مش موجود في
-- search_path بتاع الدوال (`public, pg_temp`) → النداء بيفشل.
--
-- اللي بيتغيّر:
--   1. private.phone_mac(text, text) — غلاف واحد لـ hmac، بيتعمل بـ
--      سكيما الـ pgcrypto اللي موجودة فعلاً (مش مفترضة)، فالخطأ ده ميتكررش.
--   2. set_my_phone_hash / match_contacts بقت تستخدمه، والبصمة المخزنة
--      تفضل HMAC(sha256(number), pepper) — الـ pepper على السيرفر بس.
--   3. حدود معدل أوسع من patch_046: لكل مستخدم (20/دقيقة، 200/ساعة،
--      25 ألف بصمة/يوم) + حد عام لكل التطبيق (400 نداء/دقيقة،
--      400 ألف بصمة/يوم). الحد اليومي على عدد البصمات هو اللي بيخلي
--      تعداد الأرقام مش عملي حتى لو حد عمل حسابات كتير.
--   4. backfill: أي بصمة قديمة لسه في public.profiles.phone_hash
--      (لو الـ update بتاع patch_019 ما اشتغلش) بتتحوّل لـ peppered
--      في private.phone_hashes قبل ما العمود يتفضّى، فمحدش بيخسر اكتشاف.
--   5. my_phone_linked() — الواجهة كانت بتقرأ profiles.phone_hash عشان
--      تعرف الرقم مربوط ولا لأ، وبعد patch_019 العمود ده دايماً null
--      فكل مستخدم مربوط كان شايف «اربطه». الدالة دي بترجّع الحالة الحقيقية.
--   6. phone_discovery_health() — أرقام للتحقق بعد التطبيق (للمالك بس).
--
-- الرجوع: patch_046_match_contacts_rate_limit.sql + patch_019_phone_hash_pepper.sql
-- (بس ساعتها المطابقة هترجع توقف بخطأ hmac).

begin;

-- ------------------------------------------------------------
-- 0) pgcrypto: لازم نعرف مكانها الحقيقي، مش نفترضه
-- ------------------------------------------------------------
create schema if not exists private;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ------------------------------------------------------------
-- 1) الجداول الخاصة (idempotent — قاعدتنا ممكن تكون فيها نسخة patch_019/046)
-- ------------------------------------------------------------
create table if not exists private.app_secrets (
  k          text primary key,
  v          text not null,
  created_at timestamptz not null default now()
);

-- حماية: لو فيه بصمات مخزنة والـ pepper ضايع، مينفعش نولّد واحد جديد —
-- ده هيبطّل كل البصمات القديمة في السكوت. لازم نرجّع الـ pepper الأصلي.
do $patch$
begin
  if not exists (select 1 from private.app_secrets where k = 'phone_hash_pepper')
     and exists (select 1 from private.phone_hashes) then
    raise exception 'pepper missing but % peppered rows exist — restore the original pepper, do not generate a new one',
      (select count(*) from private.phone_hashes);
  end if;
end
$patch$;

-- الـ pepper: 32 بايت عشوائية = 64 حرف hex. من غير pgcrypto (gen_random_uuid
-- من النواة) عشان السطر ده يشتغل في أي search_path.
-- مهم: لو الـ pepper موجود ميتغيّرش أبداً — تغييره بيبطّل كل البصمات المخزنة.
insert into private.app_secrets (k, v)
select 'phone_hash_pepper',
       replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '')
where not exists (select 1 from private.app_secrets where k = 'phone_hash_pepper');

create table if not exists private.phone_hashes (
  user_id   uuid primary key references auth.users (id) on delete cascade,
  peppered  text not null unique,
  updated_at timestamptz not null default now()
);

create table if not exists private.contact_match_log (
  user_id    uuid not null,
  at         timestamptz not null default now(),
  hash_count int not null default 0
);
alter table private.contact_match_log add column if not exists hash_count int not null default 0;

create index if not exists contact_match_log_user_at_idx
  on private.contact_match_log (user_id, at desc);
create index if not exists contact_match_log_at_idx
  on private.contact_match_log (at desc);

alter table private.app_secrets      enable row level security;
alter table private.phone_hashes     enable row level security;
alter table private.contact_match_log enable row level security;

revoke all on private.app_secrets       from anon, authenticated;
revoke all on private.phone_hashes      from anon, authenticated;
revoke all on private.contact_match_log from anon, authenticated;

-- ------------------------------------------------------------
-- 2) غلاف الـ HMAC — بيتعمل بسكيما الـ pgcrypto الموجودة فعلاً
-- ------------------------------------------------------------
do $patch$
declare
  v_schema text;
begin
  select n.nspname into v_schema
    from pg_extension e
    join pg_namespace n on n.oid = e.extnamespace
   where e.extname = 'pgcrypto';

  if v_schema is null then
    create extension pgcrypto with schema extensions;
    select n.nspname into v_schema
      from pg_extension e
      join pg_namespace n on n.oid = e.extnamespace
     where e.extname = 'pgcrypto';
  end if;

  execute format(
    'create or replace function private.phone_mac(p_hash text, p_key text) '
    'returns text language sql immutable parallel safe '
    'as $body$ select encode(%I.hmac(p_hash, p_key, ''sha256''), ''hex'') $body$',
    v_schema);
end
$patch$;

revoke all on function private.phone_mac(text, text) from public, anon, authenticated;

-- ------------------------------------------------------------
-- 3) backfill: بصمات قديمة (لو لسه في profiles) تتحوّل peppered
-- ------------------------------------------------------------
do $patch$
begin
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles' and column_name = 'phone_hash'
  ) then
    execute $sql$
      insert into private.phone_hashes (user_id, peppered)
      select p.id,
             private.phone_mac(p.phone_hash, s.v)
        from public.profiles p
       cross join private.app_secrets s
       where s.k = 'phone_hash_pepper'
         and p.phone_hash is not null
         and p.phone_hash ~ '^[0-9a-f]{64}$'
      on conflict (user_id) do update set peppered = excluded.peppered, updated_at = now()
    $sql$;
    execute 'update public.profiles set phone_hash = null where phone_hash is not null';
  end if;
end
$patch$;

-- ------------------------------------------------------------
-- 4) set_my_phone_hash: بياخد البصمة من العميل، بيضيف الـ pepper، بيخزنها خاصة
-- ------------------------------------------------------------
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

  begin
    insert into private.phone_hashes (user_id, peppered, updated_at)
    values (v_me, private.phone_mac(v_hash, v_pepper), now())
    on conflict (user_id) do update
      set peppered = excluded.peppered, updated_at = now();
  exception when unique_violation then
    -- بصمة الرقم مربوطة بحساب تاني — نفس الرسالة اللي كانت في patch_011
    raise exception 'الرقم ده متسجل على حساب تاني';
  end;

  -- العمود العام ميتكتبش تاني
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

-- ------------------------------------------------------------
-- 5) match_contacts: نفس العقد، + حدود المعدل
-- ------------------------------------------------------------
create or replace function public.match_contacts(p_hashes text[])
returns table (
  user_id      uuid,
  username     text,
  display_name text,
  phone_hash   text
)
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_pepper  text;
  v_list    text[];
  v_n       int;
  v_u_min   int;
  v_u_hour  int;
  v_u_day   int;
  v_g_min   int;
  v_g_day   int;
  c_u_min   constant int := 20;       -- نداءات في الدقيقة للمستخدم
  c_u_hour  constant int := 200;      -- نداءات في الساعة للمستخدم
  c_u_day   constant int := 25000;    -- بصمات في اليوم للمستخدم
  c_g_min   constant int := 400;      -- نداءات في الدقيقة لكل التطبيق
  c_g_day   constant int := 400000;   -- بصمات في اليوم لكل التطبيق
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
  v_n := array_length(v_list, 1);

  -- سجل قديم ميتخزنش أكتر من يومين (محتاجين يوم كامل لحساب الحد اليومي)
  delete from private.contact_match_log where at < now() - interval '2 days';

  select count(*) filter (where l.at > now() - interval '1 minute'),
         count(*) filter (where l.at > now() - interval '1 hour'),
         coalesce(sum(l.hash_count) filter (where l.at > now() - interval '1 day'), 0)
    into v_u_min, v_u_hour, v_u_day
    from private.contact_match_log l
   where l.user_id = v_me;

  if v_u_min >= c_u_min or v_u_hour >= c_u_hour or v_u_day + v_n > c_u_day then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  select count(*) filter (where l.at > now() - interval '1 minute'),
         coalesce(sum(l.hash_count) filter (where l.at > now() - interval '1 day'), 0)
    into v_g_min, v_g_day
    from private.contact_match_log l;

  if v_g_min >= c_g_min or v_g_day + v_n > c_g_day then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  insert into private.contact_match_log (user_id, hash_count) values (v_me, v_n);

  select v into v_pepper from private.app_secrets where k = 'phone_hash_pepper';
  if v_pepper is null then raise exception 'server pepper missing'; end if;

  return query
    select p.id,
           p.username,
           p.display_name,
           h.client_hash          -- بصمة المستدعي هو، مش المخزّنة
      from private.phone_hashes ph
      join public.profiles p on p.id = ph.user_id
      cross join lateral (
        select x as client_hash
          from unnest(v_list) as x
         where private.phone_mac(x, v_pepper) = ph.peppered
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

-- ------------------------------------------------------------
-- 6) my_phone_linked(): الواجهة تعرف الرقم مربوط ولا لأ من غير بصمة
-- ------------------------------------------------------------
create or replace function public.my_phone_linked()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from private.phone_hashes where user_id = (select auth.uid())
  );
$$;

revoke execute on function public.my_phone_linked() from public, anon;
grant  execute on function public.my_phone_linked() to authenticated;

-- ------------------------------------------------------------
-- 7) phone_discovery_health(): أرقام التحقق بعد التطبيق — للمالك بس
-- ------------------------------------------------------------
create or replace function public.phone_discovery_health()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'profiles_total',            (select count(*) from public.profiles),
    'profiles_plain_hash_left',  (select count(*) from public.profiles where phone_hash is not null),
    'peppered_rows',             (select count(*) from private.phone_hashes),
    'pepper_present',            exists (select 1 from private.app_secrets where k = 'phone_hash_pepper'),
    'calls_last_hour',           (select count(*) from private.contact_match_log where at > now() - interval '1 hour'),
    'hashes_last_day',           (select coalesce(sum(hash_count), 0) from private.contact_match_log where at > now() - interval '1 day')
  );
$$;

revoke execute on function public.phone_discovery_health() from public, anon, authenticated;

commit;

-- ============================================================
-- التحقق بعد التطبيق (SQL editor):
--   select public.phone_discovery_health();
--   -- المتوقع: pepper_present = true، profiles_plain_hash_left = 0،
--   --          peppered_rows = عدد اللي ربطوا أرقامهم
--
--   -- مطابقة حقيقية بحسابين (بدّل الأرقام بأرقام حسابين مسجلين):
--   select public.match_contacts(array[
--     encode(digest('+201000000001', 'sha256'), 'hex'),
--     encode(digest('+201000000002', 'sha256'), 'hex')
--   ]);
--   -- المتوقع: صف لكل رقم متسجل، وphone_hash = نفس البصمة اللي بعتّها
--
--   -- الحد: 21 نداء ورا بعض من نفس الحساب → too many requests
-- ============================================================

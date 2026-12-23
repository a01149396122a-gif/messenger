-- ============================================================
--  patch_128_remote_config_admin.sql
--  محرّك التحكم الكامل عن بُعد + صلاحيات المالك (الجزء ٣ من بريف المالك:
--  «محرّك التحكم الكامل عن بُعد»).
--
--  شغّله بعد patch_127. آمن يتشغّل أكتر من مرة: كل جدول if not exists،
--  وكل سياسة drop policy if exists قبل create policy، وكل دالة
--  create or replace، والصف الافتراضي on conflict do nothing.
--
--  اللي بيعمله:
--   1) app_admins        صلاحيات الإدارة — مصدر الحقيقة الوحيد
--   2) is_app_owner() و is_app_staff() — الدالتين اللي كل RLS بيعتمد عليهم
--   3) app_remote_config صف 'global' واحد + config_version بيتزوّد لوحده
--   4) client_error_logs سجل أعطال العميل (لمتابعة أجهزة Infinix وغيرها)
--   5) user_badges       شارات ممنوحة من السيرفر (verified / vip / developer…)
--   6) الفهارس + الـ grants + الـ realtime على جدول الإعدادات
--
--  اللي مقصود إنه مش هنا:
--   * مفيش service_role ولا أي مفتاح إداري في التطبيق: التطبيق بيشتغل
--     بالـ anon key بس، والكتابة كلها بتتحقق من RLS. لو الـ RLS رفض، السيرفر رفض.
--   * مفيش فحص إيميل ثابت في الكود: is_app_owner() بتقرا من app_admins.
--   * مفيش أي grant لـ anon في الملف ده — ولا على app_config القديم.
--     (app_config من patch_003 وبيقراه المستخدم المسجّل بس؛ سايبه زي ما هو.)
--
--  مش في الملف ده (مقصود، بره نطاق الباتش): app_announcements و
--  app_asset_catalog اللي في نفس سيكشن البريف، وباكت public_branding.
-- ============================================================


-- ------------------------------------------------------------
-- 1) app_admins: مين من الإدارة
--
-- الفحص بيحصل في Postgres مش في Flutter. لو حد فكّ الـ APK وعدّل الشرط،
-- السيرفر بيرفض الكتابة لأن الصف مش موجود هنا.
-- ------------------------------------------------------------
create table if not exists public.app_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null constraint app_admins_role_check
    check (role in ('owner', 'admin', 'moderator')),
  display_badge text not null default '❄✪✦الإمبراطور✦✪❄',
  created_at timestamptz not null default now()
);

comment on table public.app_admins is
  'صلاحيات الإدارة. مصدر الحقيقة الوحيد: أي كتابة إدارية بتتحقق من هنا عن طريق is_app_owner()، مش من التطبيق.';

alter table public.app_admins enable row level security;

-- مفيش anon خالص، ومفيش truncate/references/trigger لأي حد من الـ API.
revoke all on public.app_admins from anon;
revoke truncate, references, trigger on public.app_admins from public, authenticated;
grant select, insert, update, delete on public.app_admins to authenticated;


-- ------------------------------------------------------------
-- 2) is_app_owner() و is_app_staff()
--
-- security definer: لازم، لأن المستخدم العادي مش قادر يقرا صفوف app_admins
-- (الـ RLS بتمنعه)، فالدالة هي اللي بتقرا بدل عنه وترجّع boolean بس.
--
-- search_path = public (من غير pg_temp): دالة security definer بتشتغل
-- بصلاحيات المالك، فمفيش داعي ندي أي سكربت مؤقت فرصة يحط اسم قدامنا.
-- كل الأسماء جوه الدالة مؤهّلة بالكامل أصلاً.
-- ------------------------------------------------------------
create or replace function public.is_app_owner()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.app_admins
    where user_id = auth.uid() and role = 'owner'
  );
$$;

create or replace function public.is_app_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.app_admins
    where user_id = auth.uid() and role in ('owner', 'admin', 'moderator')
  );
$$;

comment on function public.is_app_owner() is
  'true لو المستخدم الحالي owner في app_admins. بتتستخدم في كل سياسات الكتابة الإدارية.';
comment on function public.is_app_staff() is
  'true لو المستخدم الحالي owner أو admin أو moderator. بتتستخدم لقراءة سجل الأخطاء.';

-- patch_091 بيلف على كل دوال security definer ويسحب منها execute من
-- public/anon/authenticated. الدالتين دول محتاجين execute للمستخدم المسجّل
-- (الـ RLS بتتقيّم بصلاحيات اللي بيسأل)، فبنثبّت الـ grant هنا.
-- لو patch_091 اتعاد تشغيله بعد الباتش ده، لازم يتعاد تشغيل patch_128 بعده.
revoke execute on function public.is_app_owner() from public, anon;
revoke execute on function public.is_app_staff() from public, anon;
grant execute on function public.is_app_owner() to authenticated;
grant execute on function public.is_app_staff() to authenticated;


-- ------------------------------------------------------------
-- 3) سياسات app_admins
-- ------------------------------------------------------------
drop policy if exists "staff can read own admin row" on public.app_admins;
create policy "staff can read own admin row"
  on public.app_admins for select
  to authenticated
  using (user_id = auth.uid() or public.is_app_owner());

drop policy if exists "only owner manages admins" on public.app_admins;
create policy "only owner manages admins"
  on public.app_admins for all
  to authenticated
  using (public.is_app_owner())
  with check (public.is_app_owner());


-- ------------------------------------------------------------
-- 4) app_remote_config: الإعدادات والهوية عن بُعد
--
-- صف واحد فعّال: config_key = 'global'. التطبيق بيقارن config_version
-- المحفوظ عنده باللي في الصف؛ لو نفسه، بيوقف القراءة (صفر بيانات).
--
-- updated_by on delete set null: لو حساب المالك اتمسح (patch_031)، الصف
-- بيفضل مكانه بدل ما الحذف يفشل بسبب مفتاح أجنبي.
-- ------------------------------------------------------------
create table if not exists public.app_remote_config (
  config_key text primary key default 'global',
  config_version bigint not null default 1,
  payload jsonb not null,
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

-- لو الجدول كان موجود من تشغيل البريف بالإيد في SQL Editor، المفتاح
-- الأجنبي بيكون NO ACTION وبيمنع حذف الحساب. بنصلّحه هنا بشكل idempotent.
alter table public.app_remote_config
  drop constraint if exists app_remote_config_updated_by_fkey;
alter table public.app_remote_config
  add constraint app_remote_config_updated_by_fkey
  foreign key (updated_by) references auth.users(id) on delete set null;

alter table public.app_remote_config
  drop constraint if exists app_remote_config_payload_object;
alter table public.app_remote_config
  add constraint app_remote_config_payload_object
  check (jsonb_typeof(payload) = 'object');

comment on table public.app_remote_config is
  'الإعدادات الحيّة اللي بتتغيّر من غير تحديث APK. صف واحد config_key = global.';
comment on column public.app_remote_config.config_version is
  'بيزيد تلقائيًا مع كل تعديل عن طريق trigger. التطبيق بيقارنه عنده وبيوقف القراءة لو نفسه.';

alter table public.app_remote_config enable row level security;

revoke all on public.app_remote_config from anon;
revoke truncate, references, trigger on public.app_remote_config from public, authenticated;
grant select, insert, update, delete on public.app_remote_config to authenticated;

drop policy if exists "everyone can read active remote config" on public.app_remote_config;
create policy "everyone can read active remote config"
  on public.app_remote_config for select
  to authenticated
  using (true);

drop policy if exists "only owner updates remote config" on public.app_remote_config;
create policy "only owner updates remote config"
  on public.app_remote_config for all
  to authenticated
  using (public.is_app_owner())
  with check (public.is_app_owner());


-- ترقية رقم النسخة والتوقيت تلقائيًا عند أي تعديل
create or replace function public.bump_remote_config_version()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    new.updated_by := coalesce(new.updated_by, auth.uid());
    new.updated_at := now();
    return new;
  end if;

  new.config_version := coalesce(old.config_version, 0) + 1;
  new.updated_at := now();
  -- التعديل من SQL Editor مفيش معاه JWT، فـ auth.uid() بيكون null.
  -- بنسيب updated_by اللي اتكتب بالإيد بدل ما نمسحه.
  new.updated_by := coalesce(auth.uid(), new.updated_by, old.updated_by);
  return new;
end;
$$;

revoke execute on function public.bump_remote_config_version() from public, anon, authenticated;

drop trigger if exists trg_bump_remote_config on public.app_remote_config;
create trigger trg_bump_remote_config
  before insert or update on public.app_remote_config
  for each row execute function public.bump_remote_config_version();


-- البيانات الافتراضية الجاهزة (تعديلها بعد كده من Dashboard أو من التطبيق
-- نفسه، بدون تحديث APK)
insert into public.app_remote_config (config_key, config_version, payload)
values (
  'global',
  1,
  jsonb_build_object(
    'maintenance', jsonb_build_object(
      'enabled', false,
      'message_ar', 'نجري تحديثاً سريعاً لتحسين سرعة رسايل، سنعود خلال دقائق.'
    ),
    'version_gate', jsonb_build_object(
      'min_build', 180,
      'latest_build', 185,
      'update_url', '',
      'message_ar', 'إصدار جديد من رسايل متاح بتحسينات أسرع.'
    ),
    'branding', jsonb_build_object(
      'app_title', 'رسايل',
      'developer_name', '❄✪✦الإمبراطور✦✪❄',
      'support_whatsapp', '+201120269070',
      'accent_hex', '#00E5FF',
      'gold_hex', '#FFC857',
      'hero_banner_url', '',
      'hero_banner_version', 1,
      'chat_wallpaper_url', '',
      'chat_wallpaper_version', 1,
      'splash_overlay_url', '',
      'splash_overlay_version', 1,
      'launcher_icon_alias', 'default'
    ),
    'limits', jsonb_build_object(
      'max_voice_seconds', 600,
      'max_media_mb', 25,
      'edit_window_seconds', 900,
      'delete_everyone_seconds', 3600,
      'story_ttl_hours', 24,
      'max_forward_chats', 5,
      'notif_banner_ms', 4500,
      'max_reaction_emojis', jsonb_build_array('❤️', '🔥', '😂', '😮', '😢', '👍', '👑')
    ),
    'flags', jsonb_build_object(
      'voice_lock_enabled', true,
      'stories_enabled', true,
      'calls_enabled', true,
      'stickers_enabled', true,
      'dynamic_notif_enabled', true,
      'inline_quick_reply', true,
      'registration_open', true
    ),
    'rollouts', jsonb_build_object(
      'new_voice_ecg', 100,
      'experimental_theme_skin', 0
    )
  )
)
on conflict (config_key) do nothing;


-- Realtime: تعديل الصف بيوصل للتطبيق في أقل من ثانية من غير APK جديد.
-- الإضافة محتاجة حراسة: إضافة جدول لمنشور موجود بالفعل بترمي
-- 42710 duplicate_object لو اتشغّلت مرتين (نفس حيلة patch_061/102/103).
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'app_remote_config'
     )
  then
    alter publication supabase_realtime add table public.app_remote_config;
  end if;
end $$;


-- ------------------------------------------------------------
-- 5) client_error_logs: أعطال المستخدمين الحقيقية على أجهزتهم
--
-- المستخدم بيكتب صفه بنفسه بس (user_id = نفسه، أو null لو الحادثة حصلت
-- قبل ما الجلسة تتقرا). القراءة للإدارة فقط، ومفيش update/delete لأي حد
-- من الـ API — الصفوف دي دليل، مش حاجة تتعدّل.
-- ------------------------------------------------------------
create table if not exists public.client_error_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  app_build int not null,
  device_model text,
  os_version text,
  screen_name text,
  error_message text not null,
  created_at timestamptz not null default now()
);

-- سقف على طول الرسالة: صف واحد بـ 10 ميجا بيوقف أي استعلام على الجدول.
alter table public.client_error_logs
  drop constraint if exists client_error_logs_message_len;
alter table public.client_error_logs
  add constraint client_error_logs_message_len
  check (char_length(error_message) between 1 and 4000);

comment on table public.client_error_logs is
  'أعطال العميل كما حصلت على الجهاز. الكتابة للمستخدم نفسه، القراءة للإدارة، ومفيش تعديل.';

alter table public.client_error_logs enable row level security;

revoke all on public.client_error_logs from anon;
revoke truncate, references, trigger on public.client_error_logs from public, authenticated;
grant select, insert on public.client_error_logs to authenticated;

drop policy if exists "users insert own error logs" on public.client_error_logs;
create policy "users insert own error logs"
  on public.client_error_logs for insert
  to authenticated
  with check (auth.uid() = user_id or user_id is null);

drop policy if exists "staff reads error logs" on public.client_error_logs;
create policy "staff reads error logs"
  on public.client_error_logs for select
  to authenticated
  using (public.is_app_staff());

-- القراءة الإدارية بتبدأ من الأحدث، أو من إصدار معيّن، أو من مستخدم واحد.
create index if not exists client_error_logs_created_at_idx
  on public.client_error_logs (created_at desc);

create index if not exists client_error_logs_build_created_idx
  on public.client_error_logs (app_build, created_at desc);

create index if not exists client_error_logs_user_created_idx
  on public.client_error_logs (user_id, created_at desc)
  where user_id is not null;


-- ------------------------------------------------------------
-- 6) user_badges: شارات ممنوحة من السيرفر
--
-- الشارة بتتقرا مع البروفايل، فمحتاجة تكون مقروءة لأي مستخدم مسجّل،
-- والمنح والمسح للمالك بس. القيمة محصورة في قايمة معروفة عشان العميل
-- يعرف يرسمها؛ إضافة نوع جديد = تعديل القيد ده في باتش جديد.
-- ------------------------------------------------------------
create table if not exists public.user_badges (
  user_id uuid not null references auth.users(id) on delete cascade,
  badge text not null constraint user_badges_badge_check
    check (badge in ('verified', 'vip', 'developer', 'owner', 'admin', 'moderator')),
  label_ar text,
  granted_by uuid default auth.uid() references auth.users(id) on delete set null,
  granted_at timestamptz not null default now(),
  primary key (user_id, badge)
);

comment on table public.user_badges is
  'شارات ممنوحة من السيرفر بدون لمس الكود. القراءة للجميع، والمنح للمالك.';

alter table public.user_badges enable row level security;

revoke all on public.user_badges from anon;
revoke truncate, references, trigger on public.user_badges from public, authenticated;
grant select, insert, update, delete on public.user_badges to authenticated;

drop policy if exists "everyone reads badges" on public.user_badges;
create policy "everyone reads badges"
  on public.user_badges for select
  to authenticated
  using (true);

drop policy if exists "only owner manages badges" on public.user_badges;
create policy "only owner manages badges"
  on public.user_badges for all
  to authenticated
  using (public.is_app_owner())
  with check (public.is_app_owner());


-- ------------------------------------------------------------
-- 7) الفهارس الناقصة
--
-- app_admins و app_remote_config و user_badges كل استعلاماتهم بتضرب
-- الـ primary key، فمش محتاجين فهرس زيادة. الفهارس اللي بتفرق فعلاً
-- هي بتاعة client_error_logs (فوق) لأنها الوحيدة اللي بتكبر.
-- ------------------------------------------------------------


-- التحقق بعد التطبيق:
--   -- 1) مفيش anon على أي جدول من الأربعة
--   select table_name, grantee, privilege_type
--     from information_schema.role_table_grants
--    where table_schema = 'public'
--      and table_name in ('app_admins','app_remote_config','user_badges','client_error_logs')
--    order by 1, 2, 3;                        -- مفيش صف فيه grantee = anon
--
--   -- 2) الصف الافتراضي موجود وإصداره 1
--   select config_key, config_version, jsonb_typeof(payload)
--     from public.app_remote_config;         -- global | 1 | object
--
--   -- 3) الدالتين موجودتين وبيمنعوا anon
--   select has_function_privilege('anon', 'public.is_app_owner()', 'execute'),
--          has_function_privilege('authenticated', 'public.is_app_owner()', 'execute');
--                                              -- false | true
--
--   -- 4) الريل تايم
--   select tablename from pg_publication_tables
--    where pubname = 'supabase_realtime' and tablename = 'app_remote_config';
--                                              -- صف واحد
--
--   -- 5) رفع نسخة الإعدادات (كـ owner مسجّل، من التطبيق أو من SQL)
--   update public.app_remote_config set payload = payload where config_key = 'global';
--   select config_version from public.app_remote_config;  -- 2
--
-- بعد كده، مرة واحدة بس، حدّد المالك من SQL Editor:
--   insert into public.app_admins (user_id, role)
--   values ('<auth-uuid-بتاعك>', 'owner')
--   on conflict (user_id) do update set role = 'owner';

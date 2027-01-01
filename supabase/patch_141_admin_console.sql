-- ============================================================
--  patch_141 — لوحة تحكم المالك v1
-- ============================================================
-- الشاشة: lib/features/admin/admin_console_screen.dart (٤ تابات:
-- المستخدمين / البلاغات / إعدادات عن بعد / إحصاءات).
--
-- اللي بيعمله الملف ده:
--   ١. حالة الحساب على `profiles`: حظر (banned_*) وتعليق (suspended_*).
--   ٢. `account_can_send()` — الحارس اللي بيطبّق الحظر فعليًا على الإرسال،
--      و`my_account_state()` لصاحب الحساب نفسه (بوابة العميل لاحقًا).
--   ٣. دوال الإدارة: بحث المستخدمين، تفاصيل مستخدم، تغيير حالته، مسح
--      جلساته، الإحصاءات، وقراءة/كتابة `app_remote_config`.
--   ٤. كل دالة security definer بتحرس نفسها من `is_app_staff()` أو
--      `is_app_owner()` (patch_128) — التطبيق ما بياخدش ولا صلاحية زيادة.
--
-- مش في الملف ده (مقصود):
--   * مفيش أي كتابة مباشرة على الجداول من التطبيق: كل حاجة RPC.
--   * مفيش تعديل على أعمدة `profiles` المقروءة للمستخدم (patch_045):
--     الأعمدة الجديدة مش ممنوحة لـ authenticated، فحالة الحظر مش بتتسرّب.
--   * مفيش لمس لـ settings_screen.dart — المدخل باتش منفصل.
--
-- متطلبات: patch_128 (app_admins + is_app_staff/is_app_owner) و
-- patch_136 (content_reports.status). لو مش متطبّقين، الدوال بتترفض
-- والتطبيق بيختفي بهدوء (مش بيقع).
--
-- آمن يتشغّل أكتر من مرة: كل عمود if not exists، وكل دالة
-- create or replace، وكل سياسة drop policy if exists قبل create.
-- الرجوع: patch_141_admin_console_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) حالة الحساب على profiles
--
-- الحظر = منع الإرسال + طرد الجلسات. التعليق = نفس المنع بس مؤقت
-- (الفرق في النية وبيبان للمستخدم في التقرير). العمودين منفصلين عشان
-- فك الحظر ما يلمسش التعليق والعكس.
-- ------------------------------------------------------------
alter table public.profiles
  add column if not exists banned_at       timestamptz,
  add column if not exists banned_by       uuid references auth.users (id) on delete set null,
  add column if not exists banned_reason   text,
  add column if not exists suspended_at    timestamptz,
  add column if not exists suspended_by    uuid references auth.users (id) on delete set null,
  add column if not exists suspended_reason text;

comment on column public.profiles.banned_at is
  'وقت الحظر. null = مش محظور. الحظر بيمنع الإرسال (account_can_send) وبيمسح الجلسات.';
comment on column public.profiles.suspended_at is
  'وقت تعليق الحساب. null = مش معلَّق. التعليق بيمنع الإرسال زي الحظر بس مؤقت.';

-- سقف على سبب الحظر/التعليق: نص طويل في عمود إداري بيوقف قراءة الجدول
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'profiles_state_reason_len'
  ) then
    alter table public.profiles
      add constraint profiles_state_reason_len
      check (
        (banned_reason is null or char_length(banned_reason) between 1 and 200)
        and (suspended_reason is null or char_length(suspended_reason) between 1 and 200)
      );
  end if;
end $$;

-- البحث باليوزرنيم/الاسم وترتيب الأحدث أولًا
create index if not exists profiles_created_idx
  on public.profiles (created_at desc);
create index if not exists profiles_username_lower_idx
  on public.profiles (lower(username));
create index if not exists profiles_banned_idx
  on public.profiles (banned_at) where banned_at is not null;
create index if not exists profiles_suspended_idx
  on public.profiles (suspended_at) where suspended_at is not null;

-- ------------------------------------------------------------
-- ٢) الحارس الفعلي على الإرسال
--
-- الأعمدة الجديدة مش ممنوحة لـ authenticated (نفس منطق patch_045)، فأي
-- محاولة قراءتها في سياسة RLS بترمي permission denied وتمنع الكل. عشان
-- كده الحارس دالة security definer من غير أي باراميتر: بترجّع حالة
-- المستخدم الحالي بس (بوليان)، ومفيش فيها حاجة تتسرّب.
-- ------------------------------------------------------------
create or replace function public.account_can_send()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (
      select p.banned_at is null and p.suspended_at is null
        from public.profiles p
       where p.id = auth.uid()
    ),
    true
  );
$$;

comment on function public.account_can_send() is
  'false لو الحساب الحالي محظور أو معلَّق. بتُستخدم في سياسة restrictive على الإرسال.';

revoke all on function public.account_can_send() from public, anon;
grant execute on function public.account_can_send() to authenticated;

-- حالة الحساب لصاحبه (بوابة العميل). مفيش باراميتر: الحساب الحالي بس.
create or replace function public.my_account_state()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
           when p.banned_at is not null then 'banned'
           when p.suspended_at is not null then 'suspended'
           else 'active'
         end
    from public.profiles p
   where p.id = auth.uid();
$$;

comment on function public.my_account_state() is
  'حالة الحساب الحالي: active / suspended / banned. للعميل عشان يعرض شاشة الحظر.';

revoke all on function public.my_account_state() from public, anon;
grant execute on function public.my_account_state() to authenticated;

-- سياسة restrictive: بتتجمّع بـ AND مع سياسات الإدخال الموجودة، فمش
-- بتلغيها — بتضيف شرط واحد: حساب نشط.
drop policy if exists messages_active_account on public.messages;
create policy messages_active_account
  on public.messages as restrictive
  for insert to authenticated
  with check (public.account_can_send());

-- ------------------------------------------------------------
-- ٣) مسح جلسات مستخدم (تسجيل خروج من كل الأجهزة)
--
-- auth.sessions ملك السكيما auth ومفيش عليها وصول للتطبيق، فالحذف من
-- جوه دالة definer. توكنات الإشعارات بتتشال معاها: جهاز مسجّل خروج
-- مايصحّش يفضل بيستقبل إشعارات.
-- ------------------------------------------------------------
create or replace function public.admin_clear_user_sessions(p_user uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer := 0;
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;
  if p_user is null then
    raise exception 'مستخدم غير معروف';
  end if;

  delete from auth.sessions s where s.user_id = p_user;
  get diagnostics v_count = row_count;

  -- refresh tokens بيتمسحوا مع الجلسات بالـcascade في سوبابيز؛ لو النسخة
  -- مختلفة بنمسحهم بالإيد (بشرط وجود الجدول).
  if to_regclass('auth.refresh_tokens') is not null then
    execute 'delete from auth.refresh_tokens where user_id = $1' using p_user;
  end if;

  delete from public.device_tokens d where d.user_id = p_user;

  return v_count;
end;
$$;

comment on function public.admin_clear_user_sessions(uuid) is
  'بتمسح جلسات المستخدم (كل الأجهزة) وتوكنات الإشعارات، وبترجّع عدد الجلسات الممسوحة.';

revoke all on function public.admin_clear_user_sessions(uuid) from public, anon;
grant execute on function public.admin_clear_user_sessions(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) بحث المستخدمين
--
-- الإيميل في auth.users (مش في profiles)، فالدالة definer وترجّع
-- الإيميل للإدارة بس.
-- ------------------------------------------------------------
create or replace function public.admin_users_search(
  p_query text default null,
  p_limit integer default 50
)
returns table (
  user_id       uuid,
  display_name  text,
  username      text,
  email         text,
  created_at    timestamptz,
  last_seen_at  timestamptz,
  messages_count bigint,
  state         text,
  state_reason  text
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_q     text := nullif(btrim(coalesce(p_query, '')), '');
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100);
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;

  return query
  select p.id,
         p.display_name,
         p.username,
         u.email::text,
         p.created_at,
         p.last_seen_at,
         (
           select count(*)
             from public.messages m
            where m.sender_id = p.id
              and m.deleted_at is null
         ),
         case
           when p.banned_at is not null then 'banned'
           when p.suspended_at is not null then 'suspended'
           else 'active'
         end,
         coalesce(p.banned_reason, p.suspended_reason)
    from public.profiles p
    left join auth.users u on u.id = p.id
   where v_q is null
      or p.username ilike '%' || v_q || '%'
      or p.display_name ilike '%' || v_q || '%'
      or u.email ilike '%' || v_q || '%'
   order by p.created_at desc
   limit v_limit;
end;
$$;

comment on function public.admin_users_search(text, integer) is
  'بحث الإدارة في المستخدمين بالاسم/اليوزرنيم/الإيميل مع عدد الرسايل وحالة الحساب.';

revoke all on function public.admin_users_search(text, integer) from public, anon;
grant execute on function public.admin_users_search(text, integer) to authenticated;

-- ------------------------------------------------------------
-- ٥) تفاصيل مستخدم
-- ------------------------------------------------------------
create or replace function public.admin_user_detail(p_user uuid)
returns table (
  user_id        uuid,
  display_name   text,
  username       text,
  email          text,
  created_at     timestamptz,
  last_seen_at   timestamptz,
  messages_count bigint,
  chats_count    bigint,
  reports_against bigint,
  reports_by     bigint,
  devices_count  bigint,
  state          text,
  state_reason   text,
  banned_at      timestamptz,
  suspended_at   timestamptz
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_against bigint := 0;
  v_by      bigint := 0;
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;

  -- content_reports جاي من patch_131/136. لو مش متطبّق، الإحصاء بيتصفّر
  -- بدل ما الدالة تقع: جملة plpgsql بتتحلل وقت التنفيذ، فلو الجدول مش
  -- موجود بترمي قبل ما to_regclass تتقيّم — فالفحص لازم يكون ديناميكي.
  if to_regclass('public.content_reports') is not null then
    execute $q$
      select count(*) from public.content_reports r
       where (r.target_kind = 'user' and r.target_id = $1)
          or (r.target_kind = 'message' and exists (
                select 1 from public.messages m2
                 where m2.id = r.target_id and m2.sender_id = $1
              ))
    $q$ into v_against using p_user;

    execute $q$
      select count(*) from public.content_reports r where r.reporter_id = $1
    $q$ into v_by using p_user;
  end if;

  return query
  select p.id,
         p.display_name,
         p.username,
         u.email::text,
         p.created_at,
         p.last_seen_at,
         (
           select count(*) from public.messages m
            where m.sender_id = p.id and m.deleted_at is null
         ),
         (
           select count(*) from public.chat_members cm where cm.user_id = p.id
         ),
         v_against,
         v_by,
         (
           select count(*) from public.device_tokens d where d.user_id = p.id
         ),
         case
           when p.banned_at is not null then 'banned'
           when p.suspended_at is not null then 'suspended'
           else 'active'
         end,
         coalesce(p.banned_reason, p.suspended_reason),
         p.banned_at,
         p.suspended_at
    from public.profiles p
    left join auth.users u on u.id = p.id
   where p.id = p_user;
end;
$$;

comment on function public.admin_user_detail(uuid) is
  'تفاصيل مستخدم واحد للإدارة: العضويات، الرسايل، البلاغات ضده ومنه، الأجهزة، وحالة الحساب.';

revoke all on function public.admin_user_detail(uuid) from public, anon;
grant execute on function public.admin_user_detail(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٦) تغيير حالة المستخدم (حظر / تعليق / رجوع نشط)
--
-- الحظر والتعليق بيطردوا الجلسات في نفس المعاملة: القرار بياخد مفعول
-- من اللحظة دي، مش بعد ما التوكن يخلص.
-- ------------------------------------------------------------
create or replace function public.admin_set_user_state(
  p_user   uuid,
  p_state  text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;
  if p_state not in ('active', 'suspended', 'banned') then
    raise exception 'حالة غير معروفة: %', p_state;
  end if;
  if p_user is null then
    raise exception 'مستخدم غير معروف';
  end if;
  if p_user = auth.uid() then
    raise exception 'مش ممكن تغيّر حالة حسابك';
  end if;
  if exists (
    select 1 from public.app_admins a
     where a.user_id = p_user and a.role = 'owner'
  ) then
    raise exception 'مش ممكن تغيّر حالة المالك';
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_user) then
    raise exception 'المستخدم مش موجود';
  end if;
  if v_reason is not null and char_length(v_reason) > 200 then
    raise exception 'السبب طويل — ٢٠٠ حرف كحد أقصى';
  end if;

  update public.profiles p
     set banned_at = case when p_state = 'banned' then now() else null end,
         banned_by = case when p_state = 'banned' then auth.uid() else null end,
         banned_reason = case when p_state = 'banned' then v_reason else null end,
         suspended_at = case when p_state = 'suspended' then now() else null end,
         suspended_by = case when p_state = 'suspended' then auth.uid() else null end,
         suspended_reason = case when p_state = 'suspended' then v_reason else null end
   where p.id = p_user;

  if p_state <> 'active' then
    perform public.admin_clear_user_sessions(p_user);
  end if;
end;
$$;

comment on function public.admin_set_user_state(uuid, text, text) is
  'حظر/تعليق/إرجاع حساب. الحظر والتعليق بيمسحوا الجلسات في نفس المعاملة.';

revoke all on function public.admin_set_user_state(uuid, text, text) from public, anon;
grant execute on function public.admin_set_user_state(uuid, text, text) to authenticated;

-- ------------------------------------------------------------
-- ٧) إحصاءات (قراءة بس)
-- ------------------------------------------------------------
create or replace function public.admin_stats()
returns table (
  users_count          bigint,
  chats_count          bigint,
  messages_count       bigint,
  pending_reports      bigint,
  banned_count         bigint,
  suspended_count      bigint
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_reports   bigint := 0;
  v_banned    bigint := 0;
  v_suspended bigint := 0;
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;

  if to_regclass('public.content_reports') is not null then
    execute 'select count(*) from public.content_reports where status = ''new'''
      into v_reports;
  end if;

  select count(*) into v_banned    from public.profiles p where p.banned_at is not null;
  select count(*) into v_suspended from public.profiles p where p.suspended_at is not null;

  return query
  select (select count(*) from public.profiles),
         (select count(*) from public.chats),
         (select count(*) from public.messages m where m.deleted_at is null),
         v_reports,
         v_banned,
         v_suspended;
end;
$$;

comment on function public.admin_stats() is
  'أعداد القراءة فقط: المستخدمين، المحادثات، الرسايل، البلاغات الجديدة، المحظورين، المعلَّقين.';

revoke all on function public.admin_stats() from public, anon;
grant execute on function public.admin_stats() to authenticated;

-- ------------------------------------------------------------
-- ٨) الإعدادات عن بعد: قراءة للمراجعين، كتابة للمالك
--
-- الكتابة بتمر على تحقق النوع والقيمة جوه السيرفر: قسم/مفتاح معروف،
-- نفس نوع القيمة القديمة، رقم صحيح في المدى، نص بطول معقول. التطبيق
-- بيتحقق قبله كمان، لكن السيرفر هو الحكم.
-- ------------------------------------------------------------
create or replace function public.admin_remote_config_get()
returns table (
  config_version bigint,
  updated_at     timestamptz,
  updated_by     uuid,
  payload        jsonb
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_app_staff() then
    raise exception 'مش من فريق الإدارة';
  end if;

  return query
  select c.config_version, c.updated_at, c.updated_by, c.payload
    from public.app_remote_config c
   where c.config_key = 'global';
end;
$$;

comment on function public.admin_remote_config_get() is
  'قراءة صف app_remote_config العام مع رقم نسخته (للإدارة).';

revoke all on function public.admin_remote_config_get() from public, anon;
grant execute on function public.admin_remote_config_get() to authenticated;

create or replace function public.admin_remote_config_set(p_patch jsonb)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_payload jsonb;
  v_next    jsonb;
  v_version bigint;
  v_section text;
  v_key     text;
  v_val     jsonb;
  v_old     jsonb;
  v_type    text;
begin
  if not public.is_app_owner() then
    raise exception 'الإعدادات عن بعد للمالك بس';
  end if;
  if p_patch is null or jsonb_typeof(p_patch) <> 'object' then
    raise exception 'الباتش لازم يكون كائن JSON';
  end if;
  if p_patch = '{}'::jsonb then
    raise exception 'مفيش أي تغيير في الباتش';
  end if;
  if pg_column_size(p_patch) > 20000 then
    raise exception 'الباتش كبير أوي';
  end if;

  select c.payload into v_payload
    from public.app_remote_config c
   where c.config_key = 'global'
   for update;

  if v_payload is null then
    raise exception 'صف الإعدادات العام مش موجود — طبّق patch_128';
  end if;

  v_next := v_payload;

  for v_section in select jsonb_object_keys(p_patch) loop
    if jsonb_typeof(v_payload -> v_section) <> 'object' then
      raise exception 'قسم غير معروف: %', v_section;
    end if;

    for v_key in select jsonb_object_keys(p_patch -> v_section) loop
      v_old := v_payload -> v_section -> v_key;
      if v_old is null then
        raise exception 'مفتاح غير معروف: %.%', v_section, v_key;
      end if;

      v_val := p_patch -> v_section -> v_key;
      v_type := jsonb_typeof(v_val);
      if v_type <> jsonb_typeof(v_old) then
        raise exception 'نوع غلط في %.%: متوقع % — وصل %',
          v_section, v_key, jsonb_typeof(v_old), v_type;
      end if;

      if v_type = 'number' then
        if (v_val #>> '{}') !~ '^-?[0-9]{1,9}$' then
          raise exception '%.% لازم يكون رقم صحيح', v_section, v_key;
        end if;
        if (v_val #>> '{}')::numeric < 0 or (v_val #>> '{}')::numeric > 1000000 then
          raise exception '%.% خارج المدى المسموح', v_section, v_key;
        end if;
      elsif v_type = 'string' then
        if char_length(v_val #>> '{}') > 2000 then
          raise exception '%.% أطول من ٢٠٠٠ حرف', v_section, v_key;
        end if;
      elsif v_type not in ('boolean') then
        raise exception 'نوع غير مدعوم في %.%: %', v_section, v_key, v_type;
      end if;

      v_next := jsonb_set(v_next, array[v_section, v_key], v_val, false);
    end loop;
  end loop;

  update public.app_remote_config c
     set payload = v_next,
         updated_by = auth.uid()
   where c.config_key = 'global'
  returning c.config_version into v_version;

  return v_version;
end;
$$;

comment on function public.admin_remote_config_set(jsonb) is
  'تعديل جزئي للإعدادات عن بعد (قسم/مفتاح معروف، نفس النوع، قيمة في المدى) وترجيع رقم النسخة الجديد.';

revoke all on function public.admin_remote_config_set(jsonb) from public, anon;
grant execute on function public.admin_remote_config_set(jsonb) to authenticated;

commit;

-- ============================================================
-- التحقق بعد التطبيق
-- ============================================================
--   -- 1) الأعمدة اتضافت
--   select column_name from information_schema.columns
--    where table_schema = 'public' and table_name = 'profiles'
--      and column_name like 'banned%' or column_name like 'suspended%';
--
--   -- 2) الدوال موجودة ومش ممنوحة لـ anon
--   select has_function_privilege('anon', 'public.admin_users_search(text,integer)', 'execute'),
--          has_function_privilege('authenticated', 'public.admin_users_search(text,integer)', 'execute');
--                                              -- false | true
--
--   -- 3) كـ مالك مسجّل: البحث والتفاصيل
--   select * from public.admin_users_search(null, 5);
--   select * from public.admin_user_detail('<user-uuid>');
--   select * from public.admin_stats();
--
--   -- 4) الحظر بيمنع الإرسال (من حساب محظور، إدخال رسالة)
--   --    insert into public.messages ... → new row violates row-level security policy
--
--   -- 5) الإعدادات: نوع غلط بيترفض
--   select public.admin_remote_config_set('{"limits":{"max_media_mb":"كبير"}}'::jsonb);
--                                              -- ERROR: نوع غلط في limits.max_media_mb
--   select public.admin_remote_config_set('{"limits":{"max_media_mb":30}}'::jsonb);
--                                              -- رقم النسخة الجديد

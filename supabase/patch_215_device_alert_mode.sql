-- ============================================================
--  patch_215 — وضع التنبيه لكل جهاز في device_tokens
-- ============================================================
-- التاريخ: 2027-01-02
--
-- المشكلة (شكوى عبدالله): إعدادات الإشعارات في التطبيق — «صوت/اهتزاز»،
--   وشكل التنبيه لكل نوع (صوت / صامت / باهت / مقفول) — بتتحكم في الإشعار
--   اللي **التطبيق** بيرسمه بس. الإشعار اللي بيرسمه النظام (Google Play
--   Services) والتطبيق مقفول بيستخدم قناة واحدة دايمًا (`messages_channel_v2`)
--   وهي بصوت وأهمية عالية. يعني:
--     * «مقفول» لسه بيوصل والتطبيق مقفول.
--     * «صامت» لسه بيرن والتطبيق مقفول.
--     * إقفال الصوت من الإعدادات مش بيأثر على إشعار النظام.
--
-- الحل: كل جهاز بيسجّل وضع التنبيه المختار مع التوكن، ودالة `push` بتختار
--   القناة الصح لكل جهاز، وبتتخطى الجهاز خالص لما الوضع «مقفول».
--
-- ليه عمود على الصف مش على المستخدم: الوضع إعداد **جهاز** (نفس المستخدم
--   ممكن يكون عنده تابلت بصوت وموبايل صامت)، والتوكن أصلاً لكل جهاز.
--
-- ⚠️ `device_tokens` بيتمسح ويتكتب من جديد مع كل تسجيل، فأي عمود جديد لازم
--   يتكتب في نفس نداء `register_device_token` — ده اللي بيحصل هنا. العميل
--   بيعيد التسجيل عند كل رجوع للمقدمة، وأي تغيير في الإعدادات بيستدعي
--   إعادة تسجيل فورية.
--
-- التوافق: العميل القديم بينادي بأربعة/خمسة باراميترات، والقيمة الافتراضية
--   `null` = «صوت» (نفس السلوك القديم). النسخة القديمة من الدالة بتتشال عشان
--   مايبقاش فيه overload بيضيّع الوضع.
--
-- الرجوع: patch_215_device_alert_mode_ROLLBACK.sql
-- ============================================================

alter table public.device_tokens
  add column if not exists alert_mode text;

-- القيم المسموحة بس. `null` = عميل قديم أو لسه ما سجّلش = «صوت».
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.device_tokens'::regclass
       and conname  = 'device_tokens_alert_mode_chk'
  ) then
    alter table public.device_tokens
      add constraint device_tokens_alert_mode_chk
      check (alert_mode is null or alert_mode in ('loud', 'silent', 'faded', 'off'));
  end if;
end;
$$;

-- ===== التسجيل: نفس الدالة + وضع التنبيه =====
drop function if exists public.register_device_token(text, text, boolean, text, text);
drop function if exists public.register_device_token(text, text, boolean, text);
drop function if exists public.register_device_token(text, text, boolean);
drop function if exists public.register_device_token(text, text);

create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android',
  p_supports_inline_reply boolean default false,
  p_device_id text default null,
  p_device_name text default null,
  p_alert_mode text default null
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
  v_mode   text := nullif(lower(trim(coalesce(p_alert_mode, ''))), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if length(v_token) < 20 then raise exception 'token غير صالح'; end if;
  if v_device is not null and (length(v_device) < 8 or length(v_device) > 128) then
    raise exception 'device id غير صالح';
  end if;
  if v_name is not null and length(v_name) > 64 then
    v_name := left(v_name, 64);
  end if;
  -- قيمة مش معروفة = «صوت» بدل ما الصف يترفض أو الوضع يضيع
  if v_mode is not null and v_mode not in ('loud', 'silent', 'faded', 'off') then
    v_mode := null;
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
         (user_id, token, platform, supports_inline_reply, device_id,
          device_name, alert_mode, updated_at)
  values (v_me, v_token, coalesce(nullif(trim(p_platform), ''), 'android'),
          coalesce(p_supports_inline_reply, false), v_device, v_name, v_mode, now())
  on conflict (user_id, token) do update
    set platform              = excluded.platform,
        supports_inline_reply = excluded.supports_inline_reply,
        device_id             = coalesce(excluded.device_id, public.device_tokens.device_id),
        device_name           = coalesce(excluded.device_name, public.device_tokens.device_name),
        -- العميل اللي مابيبعتش الوضع (نسخة قديمة) مايمسحش الوضع المحفوظ
        alert_mode            = coalesce(excluded.alert_mode, public.device_tokens.alert_mode),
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

revoke all on function public.register_device_token(text, text, boolean, text, text, text) from public;
grant execute on function public.register_device_token(text, text, boolean, text, text, text) to authenticated;

-- ===== التحقق بعد التطبيق =====
-- 1) من التطبيق: سجّل توكن، وبعدها
--    select token, alert_mode from public.device_tokens where user_id = auth.uid();
--    المتوقع: صف واحد، alert_mode زي ما التطبيق بعت.
-- 2) غيّر «صوت واهتزاز» لـ«مقفول» في إعدادات الإشعارات، وارجع للتطبيق:
--    alert_mode = 'off'.
-- 3) ابعت رسالة من حساب تاني والجهاز مقفول: مفيش إشعار خالص (الدالة
--    بتتخطى الجهاز).
-- 4) «صامت»: الإشعار بيوصل من غير صوت (قناة messages_channel_v2_silent).
-- 5) عميل قديم (APK قبل الباتش): alert_mode يفضل null، والإشعار زي الأول.

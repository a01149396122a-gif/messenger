-- ============================================================
-- patch_083 — قدرة "الرد من الإشعار" على مستوى الجهاز
-- ============================================================
-- ليه؟
--   الإشعار اللي بيعرضه النظام من FCM (notification object) مش ممكن يبقى
--   فيه RemoteInput — يعني مفيش زرار "رد" عليه. عشان الرد من الإشعار
--   يشتغل والتطبيق مقفول، التطبيق لازم يعرض الإشعار بنفسه، والسيرفر
--   لازم يبعتله data-only.
--
--   الأجهزة اللي عليها نسخة قديمة من التطبيق مش هتعرف تعرض إشعار
--   data-only، فلو بعتنا ليها data-only مش هتشوف إشعار خالص. عشان كده
--   العميل بيسجّل قدرته مع التوكن، والسيرفر بيختار لكل جهاز:
--     supports_inline_reply = true  → data-only (التطبيق يعرض الإشعار)
--     false/NULL                    → notification + data (زي الأول)
--
-- الرجوع: patch_083_inline_reply_capability_ROLLBACK.sql
-- ============================================================

alter table public.device_tokens
  add column if not exists supports_inline_reply boolean not null default false;

-- نسخة الدالة القديمة (بدون المعامل) تتشال، وإلا النداء بمعاملين يبقى
-- ملتبس بين النسختين. النسخة الجديدة بتقبل النداء القديم زي ما هو.
drop function if exists public.register_device_token(text, text);

create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android',
  p_supports_inline_reply boolean default false
)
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

  -- نفس الجهاز اتسجّل قبل كده بحساب تاني: شيله من هناك
  delete from public.device_tokens where token = p_token and user_id <> v_me;

  insert into public.device_tokens (user_id, token, platform, supports_inline_reply)
  values (
    v_me,
    p_token,
    left(coalesce(p_platform, 'android'), 20),
    coalesce(p_supports_inline_reply, false)
  )
  on conflict (user_id, token) do update
    set updated_at = now(),
        supports_inline_reply = excluded.supports_inline_reply;

  -- أقصى 5 أجهزة لكل مستخدم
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

grant execute on function public.register_device_token(text, text, boolean) to authenticated;

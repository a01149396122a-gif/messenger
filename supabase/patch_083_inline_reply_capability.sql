-- قدرة «الردّ من الإشعار» (inline reply) على مستوى التوكن.
--
-- ليه على التوكن مش على الحساب؟ القدرة دي بتاعة *النسخة* المتسطبة على
-- الجهاز، والحساب الواحد ممكن يكون على جهازين: واحد جديد بيدعم الردّ
-- المباشر وواحد قديم لأ. الفرق ده هو اللي بيحدد شكل الحمولة:
--   - يدعم: data-only، والتطبيق بيرسم الإشعار بنفسه (ومنها زرار الردّ).
--   - مش بيدعم: notification + data، عشان النسخ القديمة تفضل تشتغل زي ما هي.
--
-- آمنة للتشغيل أكتر من مرة.

alter table public.device_tokens
  add column if not exists supports_inline_reply boolean not null default false;

-- نفس الدالة القديمة + الباراميتر الجديد في الآخر (default false)، فالتطبيق
-- القديم اللي بيناديها بباراميترين بيكمل شغال من غير أي تغيير.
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
$$;

revoke execute on function public.register_device_token(text, text, boolean) from public;
grant  execute on function public.register_device_token(text, text, boolean) to authenticated;

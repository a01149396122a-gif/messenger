-- patch_082_username_change.sql
--
-- تغيير اسم المستخدم من التطبيق: مرة كل أسبوعين.
--
-- ليه: `claim_username` اتعملت لأول مرة بس — الـ WHERE بتاعها
-- (`onboarded = false or username = excluded.username`) بتخلّي أي تغيير
-- لحساب مكتمل يعدّي من غير خطأ ومن غير ما يحصل حاجة. فمش ممكن الواجهة
-- تنادي عليها لتغيير الاسم.
--
-- اللي هنا:
--   1) عمود `username_changed_at` — آخر مرة اتغيّر فيها الاسم.
--   2) دالة `change_username` — الصيغة 3–20 + التفرّد + قاعدة الأسبوعين،
--      وكل رفض برسالة عربية مفهومة. بترجع void.
--   3) دالة `username_change_status` — الواجهة بتقرأ منها آخر تغيير عشان
--      تقول للمستخدم فاضل قد إيه قبل ما يحاول.
--
-- `claim_username` ما اتلمستش خالص: التسجيل وإكمال البروفايل شغالين زي ما هما.

alter table public.profiles
  add column if not exists username_changed_at timestamptz;

comment on column public.profiles.username_changed_at is
  'آخر مرة غيّر فيها صاحب الحساب اسم المستخدم. null = ما غيّرهوش من أول مرة.';

-- المستخدم مش بيقدر يكتب في العمود ده من الـ API: صلاحية التحديث على
-- profiles محدودة بـ display_name و avatar_url أصلًا (000a_schema:389-390)،
-- والتأكيد هنا عشان ما يبقاش الوضع اتغيّر من غير ما حد ياخد باله.
revoke update (username_changed_at) on public.profiles from authenticated, anon;

-- ---------- 2) تغيير اسم المستخدم ----------
create or replace function public.change_username(p_username text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me       uuid := (select auth.uid());
  v_name     text := lower(trim(coalesce(p_username, '')));
  v_current  text;
  v_changed  timestamptz;
  v_cooldown constant interval := interval '14 days';
begin
  if v_me is null then
    raise exception 'مش مسجل دخول';
  end if;

  if v_name !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'صيغة اسم المستخدم غلط: من 3 لـ 20 حرف، a-z و 0-9 و _ بس';
  end if;

  select username, username_changed_at
    into v_current, v_changed
    from public.profiles
   where id = v_me;

  if v_current is null then
    raise exception 'مفيش بروفايل للحساب ده';
  end if;

  -- نفس الاسم: مفيش تغيير ومش بنحرق الميعاد.
  if v_current = v_name then
    return;
  end if;

  if v_changed is not null and now() < v_changed + v_cooldown then
    raise exception 'تقدر تغيّر اسم المستخدم مرة كل أسبوعين. باقي % يوم',
      ceil(extract(epoch from (v_changed + v_cooldown - now())) / 86400)::int;
  end if;

  update public.profiles
     set username = v_name,
         username_changed_at = now()
   where id = v_me;
exception
  when unique_violation then
    raise exception 'الاسم ده محجوز، اختار غيره';
end;
$$;

revoke execute on function public.change_username(text) from public, anon;
grant  execute on function public.change_username(text) to authenticated;

-- ---------- 3) حالة التغيير للواجهة ----------
create or replace function public.username_change_status()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
           'changed_at', p.username_changed_at,
           'can_change_at', case
             when p.username_changed_at is null then null
             else p.username_changed_at + interval '14 days'
           end
         )
    from public.profiles p
   where p.id = (select auth.uid());
$$;

revoke execute on function public.username_change_status() from public, anon;
grant  execute on function public.username_change_status() to authenticated;

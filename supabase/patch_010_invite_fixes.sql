-- ============================================================
-- patch_010_invite_fixes.sql
--
-- تصحيح حاجتين في patch_008، من غير أي تغيير في السلوك المقصود:
--
--   1) claim_username: رجّعت الشرط الأصلي اللي كان في schema.sql
--      (onboarded = false أو الاسم نفسه) — أنا كنت شيلته بالغلط في
--      patch_008، فبقى بعد التهيئة أي نداء بالاسم نفسه مبيعملش حاجة.
--      البوابة (الدعوة) فضلت زي ما هي.
--
--   2) create_invite: الباراميتر p_note كان بيتبعت ومش بيتخزن.
--      ضفنا العمود وبنخزنه.
--
-- إضافي: عمود واحد جديد بديفولت null، ودالتين create or replace.
-- ============================================================


-- ------------------------------------------------------------
-- 1) عمود الملاحظة على الأكواد
-- ------------------------------------------------------------
alter table public.invites
  add column if not exists note text;


-- ------------------------------------------------------------
-- 2) claim_username — نفس جسم schema.sql بالحرف + بوابة الدعوة
-- ------------------------------------------------------------
create or replace function public.claim_username(p_username text, p_display_name text default null)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_name    text := lower(trim(coalesce(p_username, '')));
  v_display text := nullif(trim(coalesce(p_display_name, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;

  -- البوابة (من patch_008)
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;

  if v_name !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'صيغة اسم المستخدم غلط';
  end if;

  insert into public.profiles (id, username, display_name, onboarded)
  values (v_me, v_name, coalesce(v_display, 'مستخدم'), true)
  on conflict (id) do update
     set username     = excluded.username,
         display_name = coalesce(v_display, public.profiles.display_name),
         onboarded    = true
   where public.profiles.onboarded = false
      or public.profiles.username = excluded.username;
end;
$$;

revoke execute on function public.claim_username(text, text) from public, anon;
grant  execute on function public.claim_username(text, text) to authenticated;


-- ------------------------------------------------------------
-- 3) create_invite — بيخزّن الملاحظة
-- ------------------------------------------------------------
create or replace function public.create_invite(
  p_max_uses int default 1,
  p_expires_in_days int default 14,
  p_note text default null
)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_code  text;
  v_alpha text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_uses  int  := least(greatest(coalesce(p_max_uses, 1), 1), 50);
  v_days  int  := least(greatest(coalesce(p_expires_in_days, 14), 1), 365);
  v_note  text := nullif(trim(coalesce(p_note, '')), '');
  v_tries int  := 0;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then
    raise exception 'محتاج كود دعوة الأول';
  end if;

  loop
    v_tries := v_tries + 1;
    v_code := '';
    for i in 1..8 loop
      v_code := v_code ||
        substr(v_alpha, 1 + floor(random() * length(v_alpha))::int, 1);
    end loop;

    begin
      insert into public.invites (code, created_by, expires_at, max_uses, note)
      values (v_code, v_me, now() + make_interval(days => v_days), v_uses, v_note);
      return v_code;
    exception when unique_violation then
      if v_tries >= 5 then
        raise exception 'مش قادر أولّد كود، جرب تاني';
      end if;
    end;
  end loop;
end;
$$;

revoke execute on function public.create_invite(int, int, text) from public, anon;
grant  execute on function public.create_invite(int, int, text) to authenticated;


-- ============================================================
-- للتأكد بعد التطبيق:
--   -- الاسم نفسه بعد التهيئة: المفروض يعدي من غير خطأ
--   select public.claim_username(
--     (select username from public.profiles where id = auth.uid()), null);
--
--   -- الملاحظة بتتخزن
--   select code, note from public.invites order by created_at desc limit 3;
-- ============================================================

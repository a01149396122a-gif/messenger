-- ============================================================
-- patch_008_invites.sql
--
-- نظام دعوات: التطبيق يفضل مقفول على الناس اللي عندها كود.
--
-- إضافي بالكامل: مفيش عمود في جدول موجود بيتغير، ومفيش صف بيتلمس.
-- التضييق الوحيد إن claim_username بقى يطلب دعوة — وده بعد ما بنحط
-- كل الحسابات الموجودة في allowed_users الأول، فاللي بيسطب دلوقتي
-- مش بيتقفل عليه.
--
-- الترتيب مهم: السيد (2) قبل الدوال (5،6). لو اتخطيت خطوة، الحسابات
-- الموجودة هتحتاج كود عشان تعمل أي حاجة.
-- ============================================================


-- ------------------------------------------------------------
-- 1) الجداول
-- ------------------------------------------------------------

-- الحسابات المسموح لها تدخل من غير كود (الموجودين + أي حد تتحبه يدوي).
create table if not exists public.allowed_users (
  user_id  uuid primary key references auth.users (id) on delete cascade,
  email    text,
  added_at timestamptz not null default now(),
  note     text
);

-- أكواد الدعوة. الكود نفسه هو المفتاح — 8 حروف من غير 0/O/1/I
-- عشان ما يتلخبطش لو اتقال في التليفون أو اتكتب بالإيد.
create table if not exists public.invites (
  code       text primary key,
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz,
  max_uses   int  not null default 1 check (max_uses between 1 and 50),
  uses       int  not null default 0,
  revoked    boolean not null default false
);

-- مين استخدم أنهي كود. صف واحد لكل مستخدم — الحساب بيتفتح مرة واحدة.
create table if not exists public.invite_redemptions (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  code        text not null references public.invites (code) on delete cascade,
  redeemed_at timestamptz not null default now()
);

create index if not exists invites_created_by_idx on public.invites (created_by);
create index if not exists invite_redemptions_code_idx on public.invite_redemptions (code);


-- ------------------------------------------------------------
-- 2) السيد: كل اللي عمل حساب قبل النهاردة يفضل داخل
--
-- بناخد من auth.users مش من قايمة أسماء، عشان مفيش حد يتنسى —
-- التلاتة اللي بيجربوا دلوقتي داخلين مهما كانت إيميلاتهم.
-- ------------------------------------------------------------
insert into public.allowed_users (user_id, email, note)
select u.id, u.email, 'seed: حساب موجود قبل نظام الدعوات'
from auth.users u
on conflict (user_id) do nothing;


-- ------------------------------------------------------------
-- 3) هل المستخدم مسموح؟
-- ------------------------------------------------------------
create or replace function public.is_allowed(p_user uuid default null)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
           select 1 from public.allowed_users a
            where a.user_id = coalesce(p_user, (select auth.uid()))
         )
      or exists (
           select 1 from public.invite_redemptions r
            where r.user_id = coalesce(p_user, (select auth.uid()))
         );
$$;

revoke execute on function public.is_allowed(uuid) from public, anon;
grant  execute on function public.is_allowed(uuid) to authenticated;


-- ------------------------------------------------------------
-- 4) استخدام كود دعوة
--
-- البندول بيحصل هنا بس. العميل مبيلمسش الجداول مباشرة.
-- الكود بيتقفل بعد آخر استخدام، ولو اتلغى أو انتهت مدته بيترفض.
-- ------------------------------------------------------------
create or replace function public.redeem_invite(p_code text)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_code text := upper(trim(coalesce(p_code, '')));
  v_row  public.invites%rowtype;
begin
  if v_me is null then raise exception 'not signed in'; end if;

  -- داخل بالفعل؟ مفيش داعي لكود
  if public.is_allowed(v_me) then
    return true;
  end if;

  if v_code = '' then
    raise exception 'اكتب كود الدعوة';
  end if;

  select * into v_row from public.invites where code = v_code for update;

  if not found then
    raise exception 'الكود مش موجود';
  end if;
  if v_row.revoked then
    raise exception 'الكود ده ملغي';
  end if;
  if v_row.expires_at is not null and v_row.expires_at < now() then
    raise exception 'الكود ده انتهت مدته';
  end if;
  if v_row.uses >= v_row.max_uses then
    raise exception 'الكود ده استُخدم بالكامل';
  end if;

  insert into public.invite_redemptions (user_id, code) values (v_me, v_code)
  on conflict (user_id) do nothing;

  update public.invites set uses = uses + 1 where code = v_code;

  return true;
end;
$$;

revoke execute on function public.redeem_invite(text) from public, anon;
grant  execute on function public.redeem_invite(text) to authenticated;


-- ------------------------------------------------------------
-- 5) إنشاء كود دعوة — للمسموح لهم بس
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
  v_me      uuid := (select auth.uid());
  v_code    text;
  v_alpha   text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_uses    int  := least(greatest(coalesce(p_max_uses, 1), 1), 50);
  v_days    int  := least(greatest(coalesce(p_expires_in_days, 14), 1), 365);
  v_tries   int  := 0;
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
      insert into public.invites (code, created_by, expires_at, max_uses)
      values (v_code, v_me, now() + make_interval(days => v_days), v_uses);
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


-- ------------------------------------------------------------
-- 6) إلغاء كود — لصاحبه بس
-- ------------------------------------------------------------
create or replace function public.revoke_invite(p_code text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;
  update public.invites
     set revoked = true
   where code = upper(trim(coalesce(p_code, '')))
     and created_by = v_me;
  if not found then
    raise exception 'الكود مش موجود أو مش بتاعك';
  end if;
end;
$$;

revoke execute on function public.revoke_invite(text) from public, anon;
grant  execute on function public.revoke_invite(text) to authenticated;


-- ------------------------------------------------------------
-- 7) التضييق: claim_username بقى يطلب دعوة
--
-- نفس الدالة بالحرف + شرط واحد في الأول. أي حد في allowed_users
-- (والتلاتة الموجودين اتحطوا فوق) أو استخدم كود بيعدي عادي.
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

  -- البوابة: لازم دعوة قبل ما تحجز اسم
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
   where public.profiles.onboarded = false;
end;
$$;

revoke execute on function public.claim_username(text, text) from public, anon;
grant  execute on function public.claim_username(text, text) to authenticated;


-- ------------------------------------------------------------
-- 8) RLS على الجداول الجديدة
--
-- مفيش أي كتابة مباشرة من العميل: كل حاجة من الدوال فوق.
-- القراءة: المستخدم بيشوف بياناته هو، وصاحب الكود بيشوف أكواده.
-- ------------------------------------------------------------
alter table public.allowed_users        enable row level security;
alter table public.invites              enable row level security;
alter table public.invite_redemptions   enable row level security;

drop policy if exists allowed_users_select_self on public.allowed_users;
create policy allowed_users_select_self on public.allowed_users
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists invites_select_own on public.invites;
create policy invites_select_own on public.invites
  for select to authenticated
  using (created_by = (select auth.uid()));

drop policy if exists invite_redemptions_select_self on public.invite_redemptions;
create policy invite_redemptions_select_self on public.invite_redemptions
  for select to authenticated
  using (user_id = (select auth.uid()));

revoke all on public.allowed_users      from anon, authenticated;
revoke all on public.invites            from anon, authenticated;
revoke all on public.invite_redemptions from anon, authenticated;
grant select on public.allowed_users      to authenticated;
grant select on public.invites            to authenticated;
grant select on public.invite_redemptions to authenticated;


-- ============================================================
-- خلاص.
--
-- للتأكد بعد التطبيق:
--   select count(*) from public.allowed_users;      -- لازم يساوي عدد auth.users
--   select public.is_allowed(auth.uid());           -- للمستخدم الحالي: true
--
-- لفتح حساب حد يدوي من غير كود:
--   insert into public.allowed_users (user_id, email, note)
--   select id, email, 'فتح يدوي' from auth.users where email = '...';
-- ============================================================

-- patch_036_link_previews_lockdown.sql
-- إغلاق جدول معاينات اللينكات على العملاء. NOT APPLIED — للمراجعة والتطبيق.
--
-- المشكلة: patch_035 حطّت سياسة select لأي مستخدم مسجل على link_previews.
-- الجدول ده فيه لينكات اتبعتت في شاتات خاصة، فأي مستخدم مسجل كان يقدر
-- يقرا كل اللينكات اللي في التطبيق. السياسة بتتشال خالص.
--
-- بعد كده: القراءة والكتابة بتحصل من دالة Edge بالمفتاح السري (server-side
-- only)، والعميل بيتكلم مع الدالة بس. الـ RLS بتفضل مفعّلة، وغياب أي
-- سياسة معناه صفر صفوف لأي عميل.

begin;

-- 1) شيل سياسة القراءة للعملاء
drop policy if exists link_previews_read_authenticated on public.link_previews;

-- 2) سدّ أي سياسة تانية ممكن تكون اتضافت بالغلط
do $$
declare
  pol record;
begin
  for pol in
    select polname from pg_policy
     where polrelid = 'public.link_previews'::regclass
       and polroles && array['authenticated'::regrole, 'anon'::regrole]
  loop
    execute format('drop policy if exists %I on public.link_previews', pol.polname);
    raise notice 'dropped policy %', pol.polname;
  end loop;
end $$;

-- 3) الصلاحيات على مستوى الجدول تتشال من العميل كمان (حزام وحمّالة)
revoke all on public.link_previews from anon;
revoke all on public.link_previews from authenticated;

-- 4) RLS مفعّلة وبدون سياسات = مفيش وصول للعميل
alter table public.link_previews enable row level security;
alter table public.link_previews force row level security;

commit;

-- للتحقق بعد التطبيق:
--   select count(*) from pg_policy where polrelid = 'public.link_previews'::regclass;  -- صفر
--   -- من حساب مسجل: select * from public.link_previews limit 1;  -- لازم يرجّع صفر صفوف أو خطأ صلاحية
--   -- ومن التطبيق: معاينة لينك في شات لازم تشتغل عادي (بتمر على الدالة)

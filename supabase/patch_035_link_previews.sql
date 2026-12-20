-- patch_035_link_previews.sql
--
-- كاش معاينات اللينكات بتاعة Edge Function: link-preview.
--
-- الفكرة: التطبيق بيعرض كارت صغير تحت الرسالة (صورة + عنوان + اسم الموقع).
-- الدالة بتجيب الـ Open Graph من الموقع وبتخزّنه هنا، والتطبيق بيقرا من
-- الجدول الأول قبل ما ينادي الدالة. الصلاحية 7 أيام — بعدها المعاينة
-- بتتجاب من جديد.
--
-- مين بيكتب؟ الدالة بمفتاح الخدمة (service_role) — بيتخطى RLS.
-- مين بيقرا؟ أي مستخدم مسجل (authenticated). مفيش صلاحية كتابة للعميل،
-- عشان محدش يقدر يزوّر معاينة لحد تاني.

create table if not exists public.link_previews (
  url_hash    text primary key,
  url         text not null,
  title       text,
  description text,
  image       text,
  site_name   text,
  fetched_at  timestamptz not null default now()
);

comment on table public.link_previews is
  'كاش معاينات اللينكات — بتكتبها الدالة link-preview، والتطبيق بيقرا منها.';

alter table public.link_previews enable row level security;

-- قراءة عامة لأي مستخدم مسجل
drop policy if exists link_previews_read_authenticated on public.link_previews;
create policy link_previews_read_authenticated on public.link_previews
  for select
  to authenticated
  using (true);

-- مفيش سياسة insert/update/delete: الكتابة من الدالة بمفتاح الخدمة بس.
revoke all on public.link_previews from anon;
grant select on public.link_previews to authenticated;

-- فهرس للتنضيف الدوري (مسح اللي عدّى عليه وقت طويل)
create index if not exists link_previews_fetched_at_idx
  on public.link_previews (fetched_at);

-- الصلاحية 7 أيام بتتنفّذ في الدالة والتطبيق عند القراءة، فالجدول ممكن
-- يفضل فيه صفوف قديمة. التنضيف ده اختياري (مرة كل فترة من SQL Editor):
--
--   delete from public.link_previews
--    where fetched_at < now() - interval '30 days';
--
-- التحقق بعد التشغيل:
--
--   select count(*) from public.link_previews;                      -- لازم تشتغل
--   select polname, polcmd from pg_policy
--    where polrelid = 'public.link_previews'::regclass;             -- سياسة قراءة واحدة (r)
--   select has_table_privilege('authenticated', 'public.link_previews', 'select');  -- true
--   select has_table_privilege('authenticated', 'public.link_previews', 'insert');  -- false

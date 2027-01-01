-- ============================================================
--  patch_006_revision.sql — مراجعة الرسائل (revision)
--
--  المشكلة: العميل بيسحب الرسائل بـ seq أكبر من اللي عنده، فأي تعديل
--  أو حذف لرسالة قديمة عمره ما بيوصل للعميل التاني.
--
--  الحل: عمود revision متزايد على مستوى الجدول، بيتحرك بس لما محتوى
--  الرسالة أو الحذف الناعم أو الـ metadata يتغيّروا فعلاً. العميل بيسحب
--  بـ revision بدل seq، فأي تعديل بيوصل.
--
--  آمن يتشغّل أكتر من مرة. مش بيلمس seq ولا أي تريجر موجود.
-- ============================================================

begin;

-- 1) السيكوينس والعمود
create sequence if not exists public.messages_revision_seq;
alter table public.messages add column if not exists revision bigint;

-- 2) تعبئة الصفوف القديمة بقيم متزايدة (بالترتيب الزمني)
update public.messages m
   set revision = t.rn
  from (
    select id, row_number() over (order by created_at, seq, id) as rn
      from public.messages
     where revision is null
  ) t
 where m.id = t.id
   and m.revision is null;

-- السيكوينس يكمّل بعد آخر قيمة اتعبّت
select setval(
  'public.messages_revision_seq',
  greatest(coalesce((select max(revision) from public.messages), 0), 1),
  (select count(*) > 0 from public.messages)
);

-- الصفوف الجديدة تاخد revision تلقائيًا
alter table public.messages alter column revision set default nextval('public.messages_revision_seq');

-- 3) تريجر: يزوّد revision بس لو حاجة المستخدم شافها اتغيرت
create or replace function public.tg_message_revision()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    if new.revision is null then
      new.revision := nextval('public.messages_revision_seq');
    end if;
    return new;
  end if;

  -- UPDATE: content / deleted_at / metadata بس هما اللي بيحرّكوا revision.
  -- أي تحديث تاني (زي touch للقراءة) بيسيب القيمة زي ما هي.
  if new.content    is distinct from old.content
     or new.deleted_at is distinct from old.deleted_at
     or new.metadata   is distinct from old.metadata then
    new.revision := nextval('public.messages_revision_seq');
  else
    new.revision := old.revision;
  end if;

  return new;
end;
$$;

revoke execute on function public.tg_message_revision() from public, anon, authenticated;

-- اسم التريجر بيخليه يشتغل بعد حراس التعديل (الترتيب أبجدي)،
-- وقبل messages_set_seq — فمش بيلمس seq خالص.
drop trigger if exists messages_revision on public.messages;
create trigger messages_revision
  before insert or update on public.messages
  for each row execute function public.tg_message_revision();

-- 4) فهرس السحب بالـ revision
create index if not exists messages_chat_revision_idx
  on public.messages (chat_id, revision);

commit;

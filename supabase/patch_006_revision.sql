-- ============================================================
-- patch_006: مؤشر ثاني للمزامنة (revision) — عشان التعديل والحذف يوصلوا
--
-- المشكلة الحقيقية: المزامنة بتسأل "هات كل رسالة seq أكبر من X". التعديل
-- والحذف بيحصلوا على رسائل قديمة من غير ما الـ seq يتغير، فمحدش بيشوفهم
-- غير لو فتح المحادثة وحمّل آخر 50 رسالة تاني.
--
-- الحل: عدّاد تاني (revision) بيتزوّد عند الإنشاء وعند أي تعديل أو حذف.
-- العميل بيسأل "هات كل اللي revision أكبر من Y" فييجي معاه الجديد
-- والمتعدّل والمحذوف في نفس الاستعلام.
--
-- كل ده إضافي: مفيش حذف عمود، ومفيش تغيير في seq ولا في الـ RLS.
-- ============================================================

begin;

-- 1) عدّاد واحد لكل المشروع (مش لكل محادثة) — أبسط وأسرع في المقارنة.
create sequence if not exists public.messages_revision_seq;

-- 2) العمود نفسه
alter table public.messages
  add column if not exists revision bigint;

-- 3) تعبئة الصفوف القديمة بقيمة متزايدة (مرة واحدة)
update public.messages
   set revision = nextval('public.messages_revision_seq')
 where revision is null;

-- 4) الجديد بياخد رقم تلقائي
alter table public.messages
  alter column revision set default nextval('public.messages_revision_seq');

alter table public.messages
  alter column revision set not null;

-- 5) التريجر: أي تعديل على المحتوى أو الحذف أو المرفق بيزوّد الرقم.
--    التريجرات القديمة (immutable / guard) مش بتلمس العمود ده، فمفيش تعارض.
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
  else
    if new.content    is distinct from old.content
       or new.deleted_at is distinct from old.deleted_at
       or new.metadata   is distinct from old.metadata then
      new.revision := nextval('public.messages_revision_seq');
    end if;
  end if;
  return new;
end;
$$;

revoke execute on function public.tg_message_revision() from public, anon, authenticated;

drop trigger if exists messages_revision on public.messages;
create trigger messages_revision
  before insert or update on public.messages
  for each row execute function public.tg_message_revision();

-- 6) فهرس للمزامنة: كل محادثة بترتيب الـ revision
create index if not exists messages_chat_revision_idx
  on public.messages (chat_id, revision);

commit;

-- ملاحظات للمراجعة:
-- - العميل بيقرأ بـ: where chat_id = ? and revision > ? order by revision asc
-- - قراءة الصفوف المتعدّلة محتاجة إن RLS تسمح للمستخدم يشوف الصف، وهي
--   بتسمح لأعضاء المحادثة بس — يعني اللي اتشال من المحادثة مش هيشوف
--   إن رسالته اتعدلت، وده مقصود.
-- - مفيش حذف حقيقي في أي مكان: الحذف بيتم بـ deleted_at + تفريغ المحتوى.
-- - ترتيب التريجرات: BEFORE triggers بتشتغل بترتيب الاسم أبجديًا، و
--   "messages_revision" بييجي بعد messages_guard_* وقبل messages_set_seq،
--   وده الترتيب المطلوب: الحماية ترفض الأول، وبعدها الـ revision يتحدّد،
--   وبعدها messages_set_seq يظبط seq.
-- - الأسماء هنا مطابقة للمطبّق فعليًا على قاعدة البيانات الحيّة.

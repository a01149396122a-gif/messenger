-- ============================================================
--  patch_172_polls_ROLLBACK.sql — تراجع استطلاع الرأي
-- ============================================================
-- بيرجّع القاعدة زي ما كانت قبل patch_172 بالحرف:
--   ١) التريجر والدوال بتتشال.
--   ٢) الجداول التلاتة بتتشال (الأصوات والخيارات بتروح معاهم بالـcascade).
--   ٣) رسايل الاستطلاع بتتحذف — قيد النوع الأصلي مفيهوش 'poll'، فلو
--      سيبناها الـalter تحت هيفشل. (رسايل الاستطلاع محتواها سؤال الاستطلاع
--      نفسه، ومفيش طريقة تعرضه بعد ما الجدول يتشال.)
--   ٤) قيد `messages_type_check` بيرجع لقيمته الأصلية.
--
-- آمن يتشغّل أكتر من مرة: كل سطر بـif exists / drop if exists.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) التريجر والدوال
-- ------------------------------------------------------------
drop trigger if exists poll_votes_broadcast on public.poll_votes;
drop function if exists public.tg_broadcast_poll_vote();

drop function if exists public.poll_vote(uuid, uuid[]);
drop function if exists public.poll_results(uuid, uuid[]);
drop function if exists public.create_poll(
  uuid, text, text[], boolean, boolean, timestamptz, uuid, text
);
drop function if exists public._poll_json(uuid, uuid);

-- ------------------------------------------------------------
-- ٢) الجداول
-- ------------------------------------------------------------
drop table if exists public.poll_votes;
drop table if exists public.poll_options;
drop table if exists public.polls;

-- ------------------------------------------------------------
-- ٣) رسايل الاستطلاع وقيد النوع
-- ------------------------------------------------------------
delete from public.messages where type = 'poll';

alter table public.messages drop constraint if exists messages_type_check;
alter table public.messages add constraint messages_type_check
  check (type = any (array[
    'text'::text, 'image'::text, 'file'::text, 'voice'::text,
    'sticker'::text, 'system'::text
  ]));

commit;

-- التحقق بعد التراجع:
--   select count(*) from public.messages where type = 'poll';   -- 0
--   select count(*) from pg_tables
--    where schemaname = 'public' and tablename in ('polls','poll_options','poll_votes'); -- 0
--   select proname from pg_proc
--    where proname in ('create_poll','poll_vote','poll_results','_poll_json'); -- 0

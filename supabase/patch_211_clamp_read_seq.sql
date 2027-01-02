-- patch_211_clamp_read_seq.sql
--
-- تصحيح لمرة واحدة للبيانات الموجودة: `chat_members.last_read_seq` أعلى من
-- `chats.seq` في شاتات اتعملها حذف صفوف قبل كده.
--
-- الـclamp اللي في patch_210 شغال جوه لوب على الشاتات اللي اتنضّفت في نفس
-- الدورة بس — فالشاتات اللي اتأثرت قبل كده **مش هتتلمس أبدًا**. الإصلاح
-- للمستقبل حاجة، والموجود حاجة تانية.
--
-- رجوع: patch_211_clamp_read_seq_ROLLBACK.sql (بيرجّع القيم المحفوظة).

begin;

-- القيم القديمة بتتحفظ قبل التعديل، عشان الرجوع يبقى ممكن بالحرف.
create table if not exists public._patch_211_backup (
  chat_id     uuid not null,
  user_id     uuid not null,
  old_read    bigint,
  taken_at    timestamptz not null default now(),
  primary key (chat_id, user_id)
);

insert into public._patch_211_backup (chat_id, user_id, old_read)
select cm.chat_id, cm.user_id, cm.last_read_seq
  from public.chat_members cm
  join public.chats c on c.id = cm.chat_id
 where cm.last_read_seq > c.seq
on conflict (chat_id, user_id) do update
  set old_read = excluded.old_read, taken_at = now();

update public.chat_members cm
   set last_read_seq = c.seq
  from public.chats c
 where c.id = cm.chat_id
   and cm.last_read_seq > c.seq;

-- التحقق: المفروض صفر
--   select count(*) from public.chat_members cm
--     join public.chats c on c.id = cm.chat_id
--    where cm.last_read_seq > c.seq;

commit;

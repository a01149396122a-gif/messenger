-- patch_096: عدّاد غير المقروء ما يعدّش رسايلك انت
--
-- المشكلة: unread_count كان c.seq - last_read_seq. لو انت اللي باعت آخر
-- رسالة ولسه ماعلّمتش المحادثة مقروءة، العدّاد بيفضل موجب، فتطلع شارة
-- «٢» على محادثة كل اللي فيها منك. ده مش قرار رسم، ده رقم غلط.
--
-- الحل من الاتجاهين، وبيتفقوا على نفس النتيجة:
--   ١) تريجر: لما تبعت رسالة، آخر قراءة بتاعتك بتتقدّم لنفس seq الرسالة،
--      فالعدّاد بيرجع صفر من المصدر لأي واجهة تقرا العدّاد.
--   ٢) view: نفس الحقيقة محسوبة كمان من last_sender_id، عشان المحادثات
--      القديمة اللي اتسجلت قبل التريجر ما تفضلش بشارة قديمة.
--
-- مفيش تغيير في العقد: نفس الأعمدة والترتيب والأسماء.
-- التطبيق عليه كمان حارس واجهة (شارة مش بتتعرض لو آخر مرسل هو صاحب
-- الحساب) كطبقة دفاع تانية، مش بديل.
--
-- ملاحظة: مايتطبقش على قاعدة حقيقية غير بعد مراجعة صاحب المشروع.

begin;

-- ============================================================
-- ١) رسالتك بقت مقروءة بالنسبة لك
-- ============================================================
create or replace function public.tg_own_message_advances_read()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  -- بيمشي لقدّام بس: لو last_read_seq أحدث من الرسالة دي ما ينزلش بيها.
  update public.chat_members m
     set last_read_seq = greatest(coalesce(m.last_read_seq, 0::bigint), new.seq)
   where m.chat_id = new.chat_id
     and m.user_id = new.sender_id;
  return null;
end;
$$;

revoke execute on function public.tg_own_message_advances_read()
  from public, anon, authenticated;

drop trigger if exists messages_own_read on public.messages;
create trigger messages_own_read
  after insert on public.messages
  for each row
  when (new.sender_id is not null)
  execute function public.tg_own_message_advances_read();

-- ============================================================
-- ٢) نفس تعريف patch_086 بالحرف + قاعدة الشارة
-- ============================================================
create or replace view public.chat_list with (security_invoker = true) as
select c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
       case
         when c.seq <= coalesce(m.cleared_seq, 0::bigint) then ''::text
         when exists (
           select 1 from public.messages lm
            where lm.chat_id = c.id
              and lm.seq = c.seq
              and lm.expires_at is not null
              and lm.expires_at <= now()
         ) then ''::text
         else c.last_message_text
       end as last_message_text,
       c.last_message_at, c.last_sender_id, m.role as my_role,
       (select coalesce(json_agg(json_build_object(
         'user_id', cm.user_id,
         'role', cm.role,
         'username', p.username,
         'display_name', p.display_name,
         'avatar_url', p.avatar_url,
         'last_read_seq', case when c.type = 'direct'::text then cm.last_read_seq else null::bigint end
       )), '[]'::json)
        from public.chat_members cm
        left join public.profiles p on p.id = cm.user_id
        where cm.chat_id = c.id) as members,
       m.last_read_seq as my_last_read_seq,
       -- الشارة حقيقة واحدة في مكان واحد: صفر لو آخر رسالة منّي، وإلا الفرق
       -- مقصوص عند صفر.
       case
         when c.last_sender_id is not distinct from (select auth.uid()) then 0::bigint
         else greatest(c.seq - coalesce(m.last_read_seq, 0::bigint), 0::bigint)
       end as unread_count,
       (select min(cm2.last_read_seq)
          from public.chat_members cm2
         where cm2.chat_id = c.id and cm2.user_id <> (select auth.uid())) as group_min_read_seq,
       c.disappearing_seconds
  from public.chats c
  join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid());

revoke all on public.chat_list from anon;
grant select on public.chat_list to authenticated;

commit;

-- ============================================================
-- ROLLBACK (يدوي عند الحاجة)
-- ============================================================
-- drop trigger if exists messages_own_read on public.messages;
-- drop function if exists public.tg_own_message_advances_read();
-- ثم إعادة تعريف الـview من patch_086_disappearing_messages.sql كما هي.

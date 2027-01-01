-- patch_109_presence_and_list_flags_ROLLBACK.sql
--
-- إرجاع patch_109 زي ما كان بالظبط: يشيل سياستين الحضور والدالة والفهرس،
-- ويرجّع chat_list لنصه القديم (من غير الأعمدة الجديدة).
--
-- ملاحظة: create or replace view مش بيعرف يشيل عمود، فإرجاع الـ view
-- محتاج drop + create. لو مش مستعجل على الأعمدة الزيادة، سيبها: وجودها
-- مش بيكسر أي نسخة قديمة، والـ rollback الجزئي (سياسات + دالة + فهرس)
-- كفاية لو المشكلة في الحضور بس.
--
-- الترتيب مهم: السياسات بتتشال قبل الدالة (السياسة بتستخدمها).

begin;

drop policy if exists chat_members_presence_read  on realtime.messages;
drop policy if exists chat_members_presence_track on realtime.messages;
drop function if exists public.realtime_topic_presence();
drop index if exists public.chat_members_user_pinned_idx;

-- نص chat_list اللي كان شغال قبل patch_109 (pg_get_viewdef يوم ٢١‎/١٢‎/٢٠٢٦)
drop view if exists public.chat_list;
create view public.chat_list with (security_invoker = true) as
select c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
  case when c.seq <= coalesce(m.cleared_seq, 0) then ''::text
       when exists (select 1 from public.messages lm
                     where lm.chat_id = c.id and lm.seq = c.seq
                       and lm.expires_at is not null and lm.expires_at <= now())
       then ''::text else c.last_message_text end as last_message_text,
  c.last_message_at, c.last_sender_id, m.role as my_role,
  (select coalesce(json_agg(json_build_object(
     'user_id', cm.user_id, 'role', cm.role, 'username', p.username,
     'display_name', p.display_name, 'avatar_url', p.avatar_url,
     'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end
   )), '[]'::json)
     from public.chat_members cm left join public.profiles p on p.id = cm.user_id
    where cm.chat_id = c.id) as members,
  m.last_read_seq as my_last_read_seq,
  greatest(c.seq - coalesce(m.last_read_seq, 0), 0) as unread_count,
  (select min(cm2.last_read_seq) from public.chat_members cm2
    where cm2.chat_id = c.id and cm2.user_id <> (select auth.uid())) as group_min_read_seq,
  c.disappearing_seconds
from public.chats c
join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid());

revoke all on public.chat_list from anon;
grant select on public.chat_list to authenticated;

commit;

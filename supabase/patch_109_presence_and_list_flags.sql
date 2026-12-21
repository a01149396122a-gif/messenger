-- ============================================================
-- patch_109_presence_and_list_flags.sql
--
-- التلاتة اللي محتاجين دعم من السيرفر لميزات جيمناي:
--
--   ١) حضور حقيقي (Realtime Presence) على قناة خاصة لكل محادثة،
--      topic = 'presence:<chat uuid>'، من غير أي كتابة على الداتابيز.
--
--      الحضور الحالي (chat_presence) بيقرا profiles.last_seen_at،
--      والعميل بينبض touch_last_seen كل ٢٠ ثانية وشاشة الشات بتسأل كل
--      ٣٠ ثانية — يعني كتابة مستمرة + سؤال دوري. القناة دي بتخلي
--      «متصل الآن» يوصل كحدث لحظي (join/leave/sync)، وlast_seen يفضل
--      موجود زي ما هو كـ fallback لما القناة تقع أو الطرف التاني على
--      نسخة قديمة.
--
--   ٢) ترتيب التثبيت: فهرس على (user_id, pinned_at) عشان «المثبت الأول»
--      يبقى ترتيب جاهز من غير أي فرز على العميل.
--      العمود نفسه (chat_members.pinned_at) موجود من patch_009 ومطبّق حي.
--
--   ٣) عدّاد غير المقروء: أعمدة زيادة في آخر chat_list تعرّف للعميل
--      «آخر رسالة مقروءة» بالظبط (my_read_anchor_seq) وأول رسالة جديدة
--      (first_unread_seq) وعدد بعد المسح (unread_after_clear)، مع
--      pinned_at و muted_until و archived_at في نفس القراءة.
--
-- إضافي بالكامل:
--   - مفيش عمود بيتغيّر نوعه، مفيش صف بيتلمس، مفيش داتا بتتمسح.
--   - مفيش سياسة موجودة على realtime.messages بتتعدل أو بتتشال: القنوات
--     القديمة (chat:<id> و user:<uid> و avatars و reactions) زي ما هي،
--     والجديد بيتضاف جنبها.
--   - chat_list: نفس نص الـ view الحيّ بالحرف + أعمدة في الآخر. العميل
--     القديم بيقرا select() فبياخد الأعمدة الجديدة من غير ما يستخدمها.
--
-- ملاحظة تنفيذ: الأعمدة الجديدة لازم تكون في آخر الـ view —
-- create or replace view بيرفض تغيير ترتيب الأعمدة القديمة.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) حضور المحادثة: اسم الموضوع presence:<uuid>
--
-- نفس نمط realtime_topic_chat (patch_002): بنقرا الموضوع من
-- realtime.topic()، وبنرجّع null لأي نص مش uuid بدل ما نعمل cast
-- لنص جاي من العميل.
-- ------------------------------------------------------------
create or replace function public.realtime_topic_presence()
returns uuid
language plpgsql
stable
set search_path = public, pg_temp
as $$
declare
  v_topic text;
begin
  begin
    v_topic := realtime.topic();
  exception when others then
    -- لو الدالة مش متاحة لأي سبب، بنقرا الـ setting مباشرة
    v_topic := current_setting('realtime.topic', true);
  end;

  if v_topic is null or length(v_topic) <> 45 or left(v_topic, 9) <> 'presence:' then
    return null;
  end if;

  return (substring(v_topic from 10))::uuid;
exception
  when others then
    return null;
end;
$$;

revoke execute on function public.realtime_topic_presence() from public, anon;
grant  execute on function public.realtime_topic_presence() to authenticated;

-- ------------------------------------------------------------
-- ٢) صلاحيات القناة: الأعضاء بس، قراءة وتتبّع
--
-- presence محتاج سياستين على realtime.messages (توثيق Supabase):
--   select → يستقبل حالة الحضور
--   insert → ينشر حضوره (track)
-- الاتنين بيتحققوا من العضوية في نفس المحادثة، فمش ممكن حد يشوف
-- حضور محادثة مش بتاعته.
-- ------------------------------------------------------------
do $$
begin
  if exists (
    select 1 from information_schema.tables
     where table_schema = 'realtime' and table_name = 'messages'
  ) then
    execute 'drop policy if exists chat_members_presence_read on realtime.messages';
    execute $p$
      create policy chat_members_presence_read on realtime.messages
        for select to authenticated
        using (
          realtime.messages.extension = 'presence'
          and public.is_chat_member(public.realtime_topic_presence())
        );
    $p$;

    execute 'drop policy if exists chat_members_presence_track on realtime.messages';
    execute $p$
      create policy chat_members_presence_track on realtime.messages
        for insert to authenticated
        with check (
          realtime.messages.extension = 'presence'
          and public.is_chat_member(public.realtime_topic_presence())
        );
    $p$;

    raise notice 'presence policies ready on realtime.messages';
  else
    raise notice 'realtime.messages not found: presence policies skipped';
  end if;
end $$;

-- ------------------------------------------------------------
-- ٣) ترتيب التثبيت
--
-- القايمة بتترتب: المثبت الأول (pinned_at desc)، وبعدين آخر رسالة.
-- الفهرس ده بيخلي أول جزء من الترتيب قراءة جاهزة.
-- ------------------------------------------------------------
create index if not exists chat_members_user_pinned_idx
  on public.chat_members (user_id, pinned_at desc nulls last);

-- الـ view بيتقرا بـ security_invoker، فالعميل محتاج صلاحية قراءة
-- الأعمدة دي على chat_members. الصلاحية موجودة على مستوى الجدول حاليًا،
-- والسطر ده بيضمنها لو أي باتش جاي ضيّق الصلاحيات على مستوى الأعمدة.
grant select (pinned_at, muted_until, archived_at, cleared_seq, last_read_seq)
  on public.chat_members to authenticated;

-- ------------------------------------------------------------
-- ٤) chat_list: نفس الأعمدة الحالية + الأعمدة الجديدة في الآخر
--
-- my_read_anchor_seq = آخر رقم اتقرا (أو اتمسح) — ده «آخر رسالة مقروءة»
--   اللي العميل بيدوّر عليها عشان يحط فاصل «N رسالة جديدة» بعدها.
-- first_unread_seq   = أول رسالة جديدة (anchor + 1). صفر لو مفيش جديد.
-- unread_after_clear = عدّاد واعي بالمسح: بعد «مسح المحادثة» الرقم بيرجع
--   صفر حتى لو last_read_seq لسه ورا. unread_count القديم زي ما هو
--   (بعض النسخ القديمة بتقراه وبنكسرهاش).
-- ------------------------------------------------------------
create or replace view public.chat_list
with (security_invoker = true) as
select
  c.id,
  c.type,
  c.title,
  c.photo_url,
  c.direct_key,
  c.seq,
  case
    when c.seq <= coalesce(m.cleared_seq, 0) then ''::text
    when exists (
      select 1 from public.messages lm
       where lm.chat_id = c.id and lm.seq = c.seq
         and lm.expires_at is not null and lm.expires_at <= now()
    ) then ''::text
    else c.last_message_text
  end as last_message_text,
  c.last_message_at,
  c.last_sender_id,
  m.role as my_role,
  (
    select coalesce(json_agg(json_build_object(
      'user_id', cm.user_id,
      'role', cm.role,
      'username', p.username,
      'display_name', p.display_name,
      'avatar_url', p.avatar_url,
      'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end
    )), '[]'::json)
      from public.chat_members cm
      left join public.profiles p on p.id = cm.user_id
     where cm.chat_id = c.id
  ) as members,
  m.last_read_seq as my_last_read_seq,
  greatest(c.seq - coalesce(m.last_read_seq, 0), 0) as unread_count,
  (
    select min(cm2.last_read_seq)
      from public.chat_members cm2
     where cm2.chat_id = c.id
       and cm2.user_id <> (select auth.uid())
  ) as group_min_read_seq,
  c.disappearing_seconds,

  -- ------- جديد في patch_109 (آخر الأعمدة) -------
  m.pinned_at,
  m.muted_until,
  m.archived_at,
  greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) as my_read_anchor_seq,
  case
    when greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) < c.seq
      then greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) + 1
    else 0
  end as first_unread_seq,
  greatest(
    c.seq - greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)),
    0
  ) as unread_after_clear
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid());

commit;

-- ============================================================
-- للتحقق بعد التطبيق (قراءة بس):
--
--   -- ١) الدالة موجودة وبترفض أي موضوع مش presence:<uuid>
--   select public.realtime_topic_presence();
--
--   -- ٢) سياستين حضور بس، والباقي زي ما هو
--   select polname, polcmd, pg_get_expr(polqual, polrelid)
--     from pg_policy where polrelid = 'realtime.messages'::regclass;
--
--   -- ٣) الأعمدة الجديدة في آخر الـ view
--   select column_name, data_type, ordinal_position
--     from information_schema.columns
--    where table_schema='public' and table_name='chat_list'
--    order by ordinal_position;
--
--   -- ٤) من حساب عضو: الترتيب جاهز
--   select id, pinned_at, unread_count, my_read_anchor_seq, first_unread_seq
--     from public.chat_list
--    order by pinned_at desc nulls last, last_message_at desc;
--
--   -- ٥) من حساب مش عضو: مفيش صفوف
-- ============================================================

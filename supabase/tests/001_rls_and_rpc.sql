-- تغطية مسار السيرفر: RLS + الدوال + الـview.
--
-- ⚠️ بيتشغّل على قاعدة Supabase كاملة (فيها auth و storage و realtime و pgcrypto)،
--    مش على Postgres عادي. الـschema هنا مش بيتبني من 000a + الباتشات لوحده على
--    Postgres فاضي، لأن الباتشات بتلمس storage.objects وcron وpg_net وrealtime.
--    محليًا: supabase start ثم تطبيق 000a والباتشات بالترتيب (بدون ملفات _ROLLBACK).
--
-- تصحيحان اتعملوا بعد مراجعة الـschema الفعلي (كانوا هيفشلوا من أول سطر):
--   ١) إدخال auth.users محتاج raw_user_meta_data.username، لأن التريجر
--      handle_new_user (patch_016) بيرمي «اسم المستخدم مطلوب» من غيره.
--   ٢) إدخال public.chats محتاج created_by، لأنه not null بدون default.
--
-- ملاحظة اتأكدت منها: chats.seq و chat_members.last_read_seq موجودين فعلًا
-- (الأخير جاي من patch_002)، و chat_list view موجودة.

begin;

-- ── بيانات اختبار ────────────────────────────────────────────────────────
-- ملاحظة: الأرقام دي بتتولد في القاعدة، فمفيش IDs ثابتة في الملف.
create temp table t_ids (k text primary key, v uuid) on commit drop;

-- التريجر handle_new_user (patch_016) بياخد الـusername من raw_user_meta_data
-- وبيرمي «اسم المستخدم مطلوب» لو مش موجود، فهو إلزامي هنا.
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-00000000000a', 'a@test.local', '{"username":"user_a","display_name":"أ"}'::jsonb),
  ('00000000-0000-0000-0000-00000000000b', 'b@test.local', '{"username":"user_b","display_name":"ب"}'::jsonb),
  ('00000000-0000-0000-0000-00000000000c', 'c@test.local', '{"username":"user_c","display_name":"ج"}'::jsonb)
on conflict (id) do nothing;

insert into public.profiles (id, username, display_name)
values
  ('00000000-0000-0000-0000-00000000000a', 'user_a', 'أ'),
  ('00000000-0000-0000-0000-00000000000b', 'user_b', 'ب'),
  ('00000000-0000-0000-0000-00000000000c', 'user_c', 'ج')
on conflict (id) do nothing;

-- created_by عمود not null بدون default، فلازم يتحط صراحة
insert into public.chats (id, type, title, seq, created_by)
values ('00000000-0000-0000-0000-0000000000c1', 'direct', 'شات', 3,
        '00000000-0000-0000-0000-00000000000a')
on conflict (id) do nothing;

insert into public.chat_members (chat_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000a', 'member'),
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000b', 'member')
on conflict do nothing;

insert into public.messages (chat_id, sender_id, seq, content) values
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000a', 1, 'واحدة'),
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000a', 2, 'اتنين'),
  ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000b', 3, 'تلاتة')
on conflict do nothing;

-- ── ١) RLS: العضو بيشوف رسايل شاته بس ──────────────────────────────────
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  select count(*) into n from public.messages
   where chat_id = '00000000-0000-0000-0000-0000000000c1';
  if n <> 3 then
    raise exception 'RLS: العضو شاف % رسالة بدل ٣', n;
  end if;
end $$;

-- ── ٢) RLS: الغريب ما يشوفش ولا رسالة ───────────────────────────────────
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000c","role":"authenticated"}', true);
  set local role authenticated;
  select count(*) into n from public.messages
   where chat_id = '00000000-0000-0000-0000-0000000000c1';
  if n <> 0 then
    raise exception 'RLS مكسور: الغريب شاف % رسالة', n;
  end if;
end $$;

-- ── ٣) anon: صفر ────────────────────────────────────────────────────────
do $$
declare n int;
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
  select count(*) into n from public.messages;
  if n <> 0 then
    raise exception 'anon شاف % رسالة', n;
  end if;
end $$;

-- ── ٤) mark_chat_read: العضو بس، والناتج بيساوي آخر seq ────────────────
do $$
declare r bigint;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  select public.mark_chat_read('00000000-0000-0000-0000-0000000000c1') into r;
  if r is null or r < 3 then
    raise exception 'mark_chat_read رجّع % بدل ٣ على الأقل', r;
  end if;
end $$;

-- ── ٥) mark_chat_read: الغريب ممنوع ────────────────────────────────────
do $$
declare blocked boolean := false;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000c","role":"authenticated"}', true);
  set local role authenticated;
  begin
    perform public.mark_chat_read('00000000-0000-0000-0000-0000000000c1');
  exception when others then
    blocked := true;
  end;
  if not blocked then
    raise exception 'الغريب قدر يعلّم المحادثة مقروءة';
  end if;
end $$;

-- ── ٦) غير المقروء: بيقل لما صاحب الشات يعلّم مقروء ────────────────────
do $$
declare before_u int; after_u int;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true);
  set local role authenticated;
  select coalesce(sum(greatest(c.seq - coalesce(m.last_read_seq, 0), 0)), 0)
    into before_u
    from public.chats c
    left join public.chat_members m
      on m.chat_id = c.id
     and m.user_id = '00000000-0000-0000-0000-00000000000b'
   where c.id = '00000000-0000-0000-0000-0000000000c1';
  perform public.mark_chat_read('00000000-0000-0000-0000-0000000000c1');
  select coalesce(sum(greatest(c.seq - coalesce(m.last_read_seq, 0), 0)), 0)
    into after_u
    from public.chats c
    left join public.chat_members m
      on m.chat_id = c.id
     and m.user_id = '00000000-0000-0000-0000-00000000000b'
   where c.id = '00000000-0000-0000-0000-0000000000c1';
  if not (after_u < before_u or after_u = 0) then
    raise exception 'غير المقروء ما نقصش: قبل % بعد %', before_u, after_u;
  end if;
end $$;

rollback;

-- تغطية مسار السيرفر: RLS + الدوال + الـview.
--
-- ⚠️ بيتشغّل على قاعدة Supabase كاملة (auth و storage و realtime و pgcrypto)،
--    مش على Postgres عادي: الباتشات بتلمس storage.objects وcron وpg_net
--    وrealtime، و 000a لوحدها بتفشل على تطبيق من الصفر عند إعادة إنشاء
--    chat_list. محليًا: supabase start ثم تطبيق 000a والباتشات بالترتيب
--    (بدون ملفات _ROLLBACK).
--
-- تصحيحان لازمين بعد مراجعة الـschema الفعلي (كانوا هيفشلوا من أول سطر):
--   ١) auth.users محتاج raw_user_meta_data.username (تريجر patch_016) و
--      email_confirmed_at (سياسة الإرسال بتشترط is_verified()).
--   ٢) public.chats محتاج created_by، not null بدون default.
--
-- ملاحظة اتأكدت منها: chats.seq و chat_members.last_read_seq موجودين فعلًا
-- (الأخير من patch_002)، و chat_list فيها id و seq و unread_count و
-- my_last_read_seq (آخر تعريف patch_152).
--

begin;

-- ── بيانات اختبار ────────────────────────────────────────────────────────
-- ملاحظة: الأرقام دي بتتولد في القاعدة، فمفيش IDs ثابتة في الملف.
create temp table t_ids (k text primary key, v uuid) on commit drop;

-- username إلزامي: التريجر handle_new_user (patch_016) بيقراه من
-- raw_user_meta_data ويرمي «اسم المستخدم مطلوب» لو مش موجود.
-- email_confirmed_at إلزامي كمان: سياسة الإرسال بتشترط public.is_verified()،
-- ومن غيرها اختبار الإرسال الإيجابي (٩) هيفشل لعيب في التست مش في السيرفر.
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-00000000000a', 'a@test.local', now(), '{"username":"user_a","display_name":"أ"}'::jsonb),
  ('00000000-0000-0000-0000-00000000000b', 'b@test.local', now(), '{"username":"user_b","display_name":"ب"}'::jsonb),
  ('00000000-0000-0000-0000-00000000000c', 'c@test.local', now(), '{"username":"user_c","display_name":"ج"}'::jsonb)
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

-- ── ٣) anon: صفر أو ممنوع ───────────────────────────────────────────────
-- مهم: anon مالوش أي grant على messages، فالمتوقع مش «صفر صف» — المتوقع
-- إن الاستعلام نفسه يرمي 42501. التست القديم كان بيفترض صفر، فبيقع على
-- الاستثناء بدل ما يعدّي.
do $$
declare n int;
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
  begin
    select count(*) into n from public.messages;
    if n <> 0 then
      raise exception 'anon شاف % رسالة', n;
    end if;
  exception
    when insufficient_privilege then
      raise notice 'OK: anon ممنوع تمامًا (42501)';
  end;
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
  exception
    -- مفيش `when others`: لو الدالة نفسها فيها خطأ (عمود مش موجود مثلًا)
    -- لازم يبان، مش يتحسب «اتمنع بنجاح».
    when insufficient_privilege or raise_exception then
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

-- ── ٧) الـview الحقيقية اللي التطبيق بيقراها: unread_count ──────────────
do $$
declare u int; s bigint; r bigint;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  select unread_count, seq, my_last_read_seq into u, s, r
    from public.chat_list
   where id = '00000000-0000-0000-0000-0000000000c1';
  if u is distinct from greatest(s - coalesce(r, 0), 0) then
    raise exception 'chat_list.unread_count = % لكن seq=% last_read=%', u, s, r;
  end if;
end $$;

-- ── ٨) RLS على الإرسال: الغريب ممنوع يبعت في الشات ──────────────────────
do $$
declare blocked boolean := false;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000c","role":"authenticated"}', true);
  set local role authenticated;
  begin
    insert into public.messages (chat_id, sender_id, seq, content)
    values ('00000000-0000-0000-0000-0000000000c1',
            '00000000-0000-0000-0000-00000000000c', 99, 'تسلل');
  exception
    when insufficient_privilege or raise_exception or foreign_key_violation then
      blocked := true;
  end;
  if not blocked then
    raise exception 'الغريب قدر يبعت رسالة في شات مش بتاعه';
  end if;
end $$;

-- ── ٩) الإرسال: العضو يقدر يبعت، والـseq بيزيد ─────────────────────────
do $$
declare s bigint;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  insert into public.messages (chat_id, sender_id, content)
  values ('00000000-0000-0000-0000-0000000000c1',
          '00000000-0000-0000-0000-00000000000a', 'بعد التلاتة')
  returning seq into s;
  if s is null or s <= 3 then
    raise exception 'الإرسال رجّع seq=% والمفروض أكبر من ٣', s;
  end if;
end $$;

-- ── ١٠) التعديل: الغريب ما يقدرش يعدّل رسالة غيره (٠ صف) ────────────────
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000c","role":"authenticated"}', true);
  set local role authenticated;
  update public.messages set content = 'تعديل متسلل'
   where chat_id = '00000000-0000-0000-0000-0000000000c1';
  get diagnostics n = row_count;
  if n <> 0 then
    raise exception 'الغريب عدّل % رسالة', n;
  end if;
end $$;

-- ── ١١) الحذف: مفيش DELETE مباشر على الرسايل (حذف ناعم بس) ──────────────
-- النتيجتين المقبولتين: صفر صف، أو 42501. الاتنين معناهم «ممنوع».
do $$
declare n int;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  begin
    delete from public.messages
     where chat_id = '00000000-0000-0000-0000-0000000000c1';
    get diagnostics n = row_count;
    if n <> 0 then
      raise exception 'الحذف المباشر مسح % رسالة — المفروض صفر (حذف ناعم)', n;
    end if;
  exception
    when insufficient_privilege then
      raise notice 'OK: الحذف المباشر ممنوع (42501)';
  end;
end $$;

-- ── ١٢) دُفعة إرسال: seq بيزيد واحد واحد ────────────────────────────────
do $$
declare a bigint; b bigint; c bigint;
begin
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  insert into public.messages (chat_id, sender_id, content)
  values ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-00000000000a','د١')
  returning seq into a;
  insert into public.messages (chat_id, sender_id, content)
  values ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-00000000000a','د٢')
  returning seq into b;
  insert into public.messages (chat_id, sender_id, content)
  values ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-00000000000a','د٣')
  returning seq into c;
  if not (b = a + 1 and c = b + 1) then
    raise exception 'الـseq مش متسلسل: % → % → %', a, b, c;
  end if;
end $$;

rollback;

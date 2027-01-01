-- ============================================================
--  اختبار الصلاحيات (RLS) — شغّله بعد schema.sql مباشرة
--
--  الهدف: تتأكد بعينك إن الصلاحيات شغالة قبل ما تعزم أي حد.
--
--  الخطوات:
--   1) غيّر التلات أرقام تحت (A و B و C).
--      هاتهم من: Authentication → Users (اضغط على المستخدم وانسخ الـ UID).
--      A = حسابك، B = حساب تاني، C = حساب تالت مش في المحادثة.
--   2) الصق الملف كله في SQL Editor واضغط Run.
--   3) اقرأ النتايج في تبويب Results، وقارنها بالجدول في آخر الملف.
--
--  الملف كله معاملة واحدة (begin ... rollback في الآخر)، فمفيش أي صف
--  بيتسجل في قاعدة البيانات — بتختبر وبس.
-- ============================================================

begin;

-- ===== غيّر التلاتة دول =====
select
  '11111111-1111-1111-1111-111111111111'::uuid as a_user,
  '22222222-2222-2222-2222-222222222222'::uuid as b_user,
  '33333333-3333-3333-3333-333333333333'::uuid as c_user;

-- تأكيد إن التلاتة موجودين فعلًا في auth.users
do $$
declare
  v_a uuid := '11111111-1111-1111-1111-111111111111';
  v_b uuid := '22222222-2222-2222-2222-222222222222';
  v_c uuid := '33333333-3333-3333-3333-333333333333';
  v_found int;
begin
  select count(*) into v_found from auth.users where id in (v_a, v_b, v_c);
  if v_found < 3 then
    raise exception 'لاقيت % مستخدم من 3 بس — غيّر الأرقام في أول الملف وخدهم من Authentication → Users', v_found;
  end if;
end $$;

-- تجهيز: بروفايل لكل واحد منهم لو مش موجود
insert into public.profiles (id, username, display_name, onboarded)
values
  ('11111111-1111-1111-1111-111111111111', 'rls_test_a', 'اختبار A', true),
  ('22222222-2222-2222-2222-222222222222', 'rls_test_b', 'اختبار B', true),
  ('33333333-3333-3333-3333-333333333333', 'rls_test_c', 'اختبار C', true)
on conflict do nothing;

-- ============================================================
-- ١) A يعمل محادثة فردية مع B (بالدالة الحقيقية مش بـ insert)
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;
select public.create_direct_chat('22222222-2222-2222-2222-222222222222'::uuid) as "١_محادثة_اتعملت";
reset role;

-- نحفظ رقم المحادثة عشان باقي الاختبارات تستخدمه
select set_config('test.chat_id', (
  select id::text from public.chats
   where direct_key =
     least('11111111-1111-1111-1111-111111111111'::uuid::text,
           '22222222-2222-2222-2222-222222222222'::uuid::text)
     || '|' ||
     greatest('11111111-1111-1111-1111-111111111111'::uuid::text,
              '22222222-2222-2222-2222-222222222222'::uuid::text)
), false) as "٢_رقم_المحادثة";

-- ============================================================
-- ٢) A يبعت رسالة — المتوقع seq = 1
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;
insert into public.messages (chat_id, sender_id, content, type)
values (current_setting('test.chat_id')::uuid,
        '11111111-1111-1111-1111-111111111111'::uuid,
        'رسالة اختبار من A', 'text');
select seq, content from public.messages
 where chat_id = current_setting('test.chat_id')::uuid order by seq;
reset role;

-- ============================================================
-- ٣) B (عضو) يقرأ — المتوقع يشوف المحادثة والرسالة
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
set local role authenticated;
select (select count(*) from public.chats)    as "٣_محادثات_بيشوفها_B",
       (select count(*) from public.messages) as "٣_رسايل_بيشوفها_B";
reset role;

-- ============================================================
-- ٤) C (مش عضو) يقرأ ويكتب — المتوقع صفر ورفض
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
set local role authenticated;
select (select count(*) from public.chats)    as "٤_محادثات_بيشوفها_C",
       (select count(*) from public.messages) as "٤_رسايل_بيشوفها_C";
do $$
begin
  insert into public.messages (chat_id, sender_id, content, type)
  values (current_setting('test.chat_id')::uuid,
          '33333333-3333-3333-3333-333333333333'::uuid,
          'محاولة كتابة من C', 'text');
  raise notice 'فشل الاختبار ٤: C قدر يكتب رسالة وهو مش عضو';
exception when others then
  raise notice 'نجح الاختبار ٤: C اترفض — %', sqlerrm;
end $$;
reset role;

-- ============================================================
-- ٥) A يضيف C كعضو ويخليه قارئ
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;
select public.add_chat_member(current_setting('test.chat_id')::uuid,
                              '33333333-3333-3333-3333-333333333333'::uuid);
select public.set_member_role(current_setting('test.chat_id')::uuid,
                              '33333333-3333-3333-3333-333333333333'::uuid,
                              'reader');
select user_id, role as "٥_دور_C" from public.chat_members
 where user_id = '33333333-3333-3333-3333-333333333333'::uuid;
reset role;

-- ============================================================
-- ٦) C (قارئ) يقرأ بس
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
set local role authenticated;
select count(*) as "٦_رسايل_بيشوفها_C_بعد_الإضافة" from public.messages;
do $$
begin
  insert into public.messages (chat_id, sender_id, content, type)
  values (current_setting('test.chat_id')::uuid,
          '33333333-3333-3333-3333-333333333333'::uuid,
          'محاولة كتابة من القارئ', 'text');
  raise notice 'فشل الاختبار ٦: القارئ قدر يكتب';
exception when others then
  raise notice 'نجح الاختبار ٦: القارئ اترفض — %', sqlerrm;
end $$;
reset role;

-- ============================================================
-- ٧) C (قارئ) يحاول يغيّر دور B
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '33333333-3333-3333-3333-333333333333', 'role', 'authenticated')::text, true);
set local role authenticated;
do $$
begin
  perform public.set_member_role(current_setting('test.chat_id')::uuid,
                                 '22222222-2222-2222-2222-222222222222'::uuid,
                                 'admin');
  raise notice 'فشل الاختبار ٧: القارئ قدر يغيّر دور حد';
exception when others then
  raise notice 'نجح الاختبار ٧: القارئ اترفض — %', sqlerrm;
end $$;
reset role;

-- ============================================================
-- ٨) B (عضو عادي) يحاول يغيّر دور C
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '22222222-2222-2222-2222-222222222222', 'role', 'authenticated')::text, true);
set local role authenticated;
do $$
begin
  perform public.set_member_role(current_setting('test.chat_id')::uuid,
                                 '33333333-3333-3333-3333-333333333333'::uuid,
                                 'admin');
  raise notice 'فشل الاختبار ٨: عضو عادي قدر يغيّر دور';
exception when others then
  raise notice 'نجح الاختبار ٨: العضو العادي اترفض — %', sqlerrm;
end $$;
reset role;

-- ============================================================
-- ٩) A (المالك) يرقّي B لأدمن — لازم تنجح
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;
select public.set_member_role(current_setting('test.chat_id')::uuid,
                              '22222222-2222-2222-2222-222222222222'::uuid,
                              'admin');
select user_id, role as "٩_دور_B" from public.chat_members
 where user_id = '22222222-2222-2222-2222-222222222222'::uuid;
reset role;

-- ============================================================
-- ١٠) آخر مالك يحاول يسيب المحادثة
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;
do $$
begin
  perform public.remove_chat_member(current_setting('test.chat_id')::uuid,
                                    '11111111-1111-1111-1111-111111111111'::uuid);
  raise notice 'فشل الاختبار ١٠: آخر مالك قدر يسيب المحادثة';
exception when others then
  raise notice 'نجح الاختبار ١٠: آخر مالك اترفض — %', sqlerrm;
end $$;
reset role;

-- ============================================================
-- ١١) A يحاول يبعت رسالة باسم B (انتحال)
-- ============================================================
select set_config('request.jwt.claims',
  json_build_object('sub', '11111111-1111-1111-1111-111111111111', 'role', 'authenticated')::text, true);
set local role authenticated;
do $$
begin
  insert into public.messages (chat_id, sender_id, content, type)
  values (current_setting('test.chat_id')::uuid,
          '22222222-2222-2222-2222-222222222222'::uuid,
          'رسالة منتحلة', 'text');
  raise notice 'فشل الاختبار ١١: A قدر يبعت باسم B';
exception when others then
  raise notice 'نجح الاختبار ١١: الانتحال اترفض — %', sqlerrm;
end $$;
reset role;

-- تنظيف وإلغاء كل حاجة
select set_config('test.chat_id', '', false);
select set_config('request.jwt.claims', '', false);
rollback;


-- ============================================================
--  معنى النتايج — اقرأ ده بعد ما تشغّل
-- ============================================================
--
--  ١  رجع uuid  →  إنشاء المحادثة شغال.
--     رجع "user not found"  →  واحد من A أو B مش عنده بروفايل (اعمل حساب
--     بيهم من التطبيق الأول).
--
--  ٢  seq = 1  →  العدّاد بيتحسب في الداتابيز صح.
--     seq = 0 أو خطأ  →  تريجر messages_set_seq مش موجود: شغّل schema.sql تاني.
--
--  ٣  B شايف 1 محادثة و1 رسالة على الأقل  →  الأعضاء بيقروا.
--     صفر  →  سياسة messages_select_member أو chats_select_member فيها مشكلة.
--
--  ٤  C شايف 0 و0  →  RLS بيمنع الغريب. ده أهم اختبار في الملف.
--     C شايف أي رقم غير الصفر  →  وقف فورًا: سياسة مفتوحة، شغّل schema.sql تاني.
--     "نجح الاختبار ٤"  →  الكتابة اترفضت صح.
--     "فشل الاختبار ٤"  →  سياسة الإدخال مفتوحة، وقف فورًا.
--
--  ٥  دور C = reader  →  إدارة الأعضاء شغالة.
--     خطأ "الأدمن أو المالك بس"  →  A مش owner في المحادثة دي.
--
--  ٦  C بيقرأ الرسالة لكن الكتابة اترفضت  →  دور القارئ شغال زي ما المفروض.
--     القارئ قدر يكتب  →  chat_can_write فيها مشكلة.
--
--  ٧  و ٨  اترفضوا  →  الأدوار محمية من الترقية الذاتية.
--     أي واحد فيهم نجح  →  ثغرة صلاحيات، وقف قبل ما تعزم حد.
--
--  ٩  دور B = admin  →  المالك لسه قادر يدير مجموعته.
--
--  ١٠  اترفض  →  مفيش محادثة بتفضل بلا مالك.
--      نجح  →  remove_chat_member محتاجة مراجعة.
--
--  ١١  اترفض  →  محدش يقدر يبعت رسالة باسم حد تاني.
--      نجح  →  سياسة الإدخال مفتوحة، وقف فورًا.
--
--  ملاحظتين:
--  • كل حاجة بترجع زي ما كانت بعد rollback — مفيش محادثات ولا رسايل بتتسجل.
--  • لو ظهر "permission denied to set role authenticated":
--    شغّل مرة واحدة  grant authenticated to postgres;  وبعدين شغّل الملف تاني.
-- ============================================================

-- patch_044_profiles_no_client_insert.sql
-- إصلاح ثغرة: العميل كان يقدر يحقن صف بروفايل بنفسه ويتخطى بوابة الدعوة
-- وقواعد claim_username.
--
-- اللي بيتغيّر:
--   1. revoke insert on public.profiles من authenticated و anon.
--   2. السياسة profiles_insert_self بقت كمان بتشترط is_allowed(auth.uid())
--      (حزام وحمّالة لو الصلاحية رجعت بأي شكل).
--
-- اللي ممكن يتأثر:
--   - صف البروفايل بيتعمل أصلًا من تريجر handle_new_user (SECURITY DEFINER،
--     مالكه بيتخطى الـ revoke)، فالتسجيل مش بيتأثر.
--   - أي كود في التطبيق بيعمل insert مباشر على profiles هيفشل. الكلاينت
--     الحالي بيعمل update بس (display_name) وبيستخدم claim_username للاسم.
--
-- التحقق بعد التطبيق:
--   -- من حساب مسجل (PostgREST): insert في profiles → permission denied
--   -- تسجيل حساب جديد: لازم يطلع صف بروفايل تلقائي
--   select count(*) from public.profiles where created_at > now() - interval '5 minutes';
--   -- اختيار اسم: select public.claim_username('test_name_1'); → يشتغل

begin;

revoke insert on public.profiles from authenticated;
revoke insert on public.profiles from anon;

drop policy if exists profiles_insert_self on public.profiles;
create policy profiles_insert_self on public.profiles
  for insert to authenticated
  with check (
    id = (select auth.uid())
    and public.is_allowed((select auth.uid()))
  );

commit;

-- patch_061: صور البروفايل (رفع، عرض، وتحديث لحظي)
--
-- ١) الـ realtime: الصورة بتتغير عند الباقيين من غير ما يقفلوا التطبيق.
--    `profiles` لصور الأشخاص، و`chats` لصور الجروبات (العمود photo_url).
--    الإضافة idempotent: لو الجدول متضاف قبل كده مش بنضيفه تاني.
-- ٢) قيد على شكل المسار: `avatar_url` بيخزّن **مسار تخزين** زي
--    `avatar/<uid>/<file>`، مش لينك. اللينك الموقّع بيموت بعد ١٥ دقيقة،
--    فلو اتخزن في الصف كل الصور تبوظ بعد ربع ساعة. القيد NOT VALID
--    عشان ما يفشلش لو فيه صفوف قديمة، وبيتحقق من أي كتابة جديدة.
--
-- ملاحظة: الرفع نفسه مش هنا — `media-upload-url` / `media-verify` في
-- دوال الحافة، وهي اللي بتتأكد إن اللي بيرفع هو صاحب المسار.

begin;

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'profiles'
  ) then
    alter publication supabase_realtime add table public.profiles;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'chats'
  ) then
    alter publication supabase_realtime add table public.chats;
  end if;
end $$;

alter table public.profiles
  drop constraint if exists profiles_avatar_path_check;

alter table public.profiles
  add constraint profiles_avatar_path_check
  check (
    avatar_url is null
    or avatar_url ~ '^avatar/[0-9a-fA-F-]{36}/[A-Za-z0-9_.-]+$'
  ) not valid;

commit;

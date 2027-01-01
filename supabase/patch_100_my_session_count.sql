-- patch_100_my_session_count.sql
-- عدد الجلسات المفتوحة على الحساب — بيستخدمه «اخرج من كل الأجهزة» في
-- الإعدادات عشان يقول للمستخدم كام جهاز هيتطرد قبل ما يوافق.
--
-- auth.sessions مش متاحة من العميل (سكيما auth مش متعرّضة على PostgREST)،
-- فالدالة دي security definer وبترجّع رقم واحد بس — مش بيانات جلسات حد.

create or replace function public.my_session_count()
returns integer
language sql
stable
security definer
set search_path = auth, public, pg_temp
as $$
  select coalesce(count(*), 0)::integer
    from auth.sessions
   where user_id = auth.uid();
$$;

revoke execute on function public.my_session_count() from public, anon;
grant execute on function public.my_session_count() to authenticated;

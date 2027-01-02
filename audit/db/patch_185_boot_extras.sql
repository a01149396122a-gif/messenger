-- patch_185_boot_extras.sql
--
-- ليه: قياس ٣١ ديسمبر على الويب (قسم ٦ في تقرير السرعة) بيّن إن الإقلاع
-- بيطلع ٨ طلبات في نفس اللحظة: boot_snapshot + سبعة تانية، منها أربعة
-- بيانات ثانوية بتتنافس مع اللقطة على نفس الاتصال:
--   profiles · profiles_public · blocked_users · privacy_settings
-- كلهم بيرجّعوا حاجات بتخصّني أنا بس، ومفيش بينهم أي اعتماد على بعض.
--
-- الدالة دي بترجّعهم في رد واحد. نفس فكرة patch_169 اللي ضمّت القايمة
-- والرايات في boot_snapshot.
--
-- **الأمان**: الدالة عادية (security invoker) ومش SECURITY DEFINER، فكل
-- قراءة جوّاها بتمر على نفس RLS/الصلاحيات اللي كانت بتمر عليها لما
-- التطبيق يقرا الجداول لوحده. مفيش أي تجاوز.
--
-- **الشكل** (JSONB):
--   {
--     "me":      {"id","username","display_name","onboarded","avatar_url"} | null,
--     "blocked": ["<uuid>", ...],     -- اللي أنا حاجبهم
--     "privacy": { ...صف privacy_settings... } | {}
--   }
--
-- ملاحظة: العمود `avatar_url` بيتقري من `profiles_public` (الـview) زي
-- ما `getProfile` بيعمل بالظبط، عشان حجب الأعمدة يفضل شغال.
--
-- اعتمادات على الشكل الحالي للجداول (لازم تتراجع قبل التنزيل):
--   public.profiles(id, username, display_name, onboarded)
--   public.profiles_public(id, username, display_name, avatar_url)
--   public.blocked_users(blocker_id, blocked_id)
--   public.privacy_settings(user_id, ...)

create or replace function public.boot_extras()
returns jsonb
language sql
stable
as $$
  with me as (select auth.uid() as uid)
  select jsonb_build_object(
    'me', (
      select jsonb_build_object(
               'id', p.id,
               'username', p.username,
               'display_name', p.display_name,
               'onboarded', p.onboarded,
               'avatar_url', pp.avatar_url
             )
      from public.profiles p
      left join public.profiles_public pp on pp.id = p.id
      where p.id = (select uid from me)
    ),
    'blocked', coalesce(
      (select jsonb_agg(b.blocked_id)
         from public.blocked_users b
        where b.blocker_id = (select uid from me)),
      '[]'::jsonb
    ),
    -- أعمدة مسمّاة، مش `to_jsonb(s)`: `to_jsonb` بيطلّع أي عمود جديد
    -- يتضاف للجدول تلقائيًا، فأي عمود حساس يتضاف بعد كده هيطلع في رد
    -- الإقلاع من غير ما حد ياخد باله. الأعمدة دي هي اللي
    -- `PrivacySettings.fromMap` بيقراها بالحرف.
    'privacy', coalesce(
      (select jsonb_build_object(
                'last_seen', s.last_seen,
                'profile_photo', s.profile_photo,
                'about', s.about,
                'status', s.status,
                'groups_add', s.groups_add,
                'read_receipts', s.read_receipts,
                'default_disappearing_seconds', s.default_disappearing_seconds,
                'media_auto_download', s.media_auto_download
              )
         from public.privacy_settings s
        where s.user_id = (select uid from me)),
      '{}'::jsonb
    )
  );
$$;

revoke all on function public.boot_extras() from public;
revoke all on function public.boot_extras() from anon;
grant execute on function public.boot_extras() to authenticated;

-- patch_119_presence_last_seen_privacy.sql
--
-- المشكلة: إعداد الخصوصية `privacy_settings.last_seen` (patch_060) بيتحكم في
-- ظهور «آخر ظهور» عن طريق `can_see_profile_field()`، والعميل ما بقاش يقدر
-- يقرا profiles.last_seen_at مباشرة (patch_045/061 شالوا الصلاحية على العمود).
-- لكن chat_presence(p_chat) — اللي بترجّع نفس المعلومة لكل أعضاء المحادثة —
-- اتعملت قبل الخصوصية (patch_045) واتعادت زي ما هي في patch_083، من غير أي
-- فحص: بترجّع last_seen_bucket لكل عضو وis_online من غير ما تسأل الإعداد.
--
-- يعني اللي مخلي «آخر ظهور: لا أحد» لسه بيبان لكل حد بيكلمه، بدقة دقيقة،
-- وحتى «أونلاين دلوقتي». الإعداد موجود في الواجهة وبيتحفظ، وبيسري على
-- readable_profile_card بس — مش على الحضور في المحادثات.
--
-- الإصلاح: نفس الدالة، ونفس الأعمدة، بس القيمة بتمر من
-- can_see_profile_field(cm.user_id, 'last_seen') — نفس الدالة اللي
-- readable_profile_card بيستخدمها، فالقرار واحد في المكانين (بما فيه الحظر
-- وجهات الاتصال والـis_allowed).
--
-- لما الإعداد يمنع: last_seen_bucket = null وis_online = false. العميل بيعرض
-- «مش معروف» بدل وقت آخر ظهور، وده سلوك واتساب نفسه (إخفاء آخر ظهور بيخفي
-- «أونلاين» كمان).
--
-- آمن يتشغّل أكتر من مرة (create or replace). التوقيع والصلاحيات زي ما هي.

begin;

create or replace function public.chat_presence(p_chat uuid)
returns table (
  user_id          uuid,
  last_seen_bucket timestamptz,
  is_online        boolean
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select cm.user_id,
         case when v.can_see then date_trunc('minute', p.last_seen_at) end,
         coalesce(v.can_see and p.last_seen_at > now() - interval '2 minutes', false)
    from public.chat_members cm
    join public.profiles p on p.id = cm.user_id
    cross join lateral (
      select public.can_see_profile_field(cm.user_id, 'last_seen') as can_see
    ) v
   where cm.chat_id = p_chat
     and public.is_chat_member(p_chat)
   order by cm.user_id;
$$;

revoke execute on function public.chat_presence(uuid) from public, anon;
grant  execute on function public.chat_presence(uuid) to authenticated;

commit;

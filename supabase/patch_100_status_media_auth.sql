-- patch_100_status_media_auth.sql
-- دالة تفويض ميديا الحالات اللي `media-read-url` بتناديها.
--
-- المشكلة: `supabase/functions/media-read-url/index.ts` بتبعت
--   admin.rpc("can_see_status_for", { p_viewer: uid, p_author: ownerId })
-- والدالة دي مش معرّفة في أي patch في الريبو. على المشروع الحالي موجودة
-- (اتعملت مباشرة على القاعدة)، فأي بيئة تتبني من الـpatches بس هتفشل في
-- قراءة أي صورة أو فيديو حالة: النداء بيرجع خطأ، والكود بيعتبره «مش مسموح»
-- ويرجّع 403 not_allowed. النص بيشتغل عادي (مالوش ميديا)، فالعيب بيبان
-- كأنه «الصور والفيديوهات مش بتفتح» بس.
--
-- الحل: تعريف الدالة هنا بنفس قواعد `can_see_status` بالحرف (patch_063)،
-- بس بمشاهد صريح بدل auth.uid() — لأن النداء جاي من edge function بـ
-- service_role، ومفيش مستخدم في الجلسة.
--
-- القواعد (زي RLS بالظبط، مفيش توسيع):
--   ١) صاحب الحالة بيشوف ميديا حالته.
--   ٢) غير كده: المشاهد لازم يكون حساب مفعّل (is_allowed)، ومفيش حظر في أي
--      اتجاه، وسياسة الخصوصية بتاعة صاحب الحالة (`privacy_settings.status`)
--      بتسمح له (everyone / contacts / nobody)، وفيه محادثة مشتركة بينهم.
--
-- الصلاحيات: service_role بس. العميل ما بيناديش الدالة دي خالص؛ RLS بتستخدم
-- can_see_status اللي بتقرا auth.uid() بنفسها.
--
-- آمن لإعادة التطبيق: create or replace + drop/grant صريحين.

begin;

create or replace function public.can_see_status_for(
  p_viewer uuid,
  p_author uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    p_viewer is not null
    and p_author is not null
    and (
      p_viewer = p_author
      or (
        public.is_allowed(p_viewer)
        and not exists (
          select 1
            from public.blocked_users b
           where (b.blocker_id = p_viewer and b.blocked_id = p_author)
              or (b.blocker_id = p_author and b.blocked_id = p_viewer)
        )
        and coalesce(
          (
            select case s.status
                     when 'everyone' then true
                     when 'contacts' then exists (
                       select 1
                         from public.privacy_contacts c
                        where c.owner_id = p_author
                          and c.contact_id = p_viewer
                     )
                     else false
                   end
              from public.privacy_settings s
             where s.user_id = p_author
          ),
          false
        )
        and exists (
          select 1
            from public.chat_members viewer
            join public.chat_members author on author.chat_id = viewer.chat_id
           where viewer.user_id = p_viewer
             and author.user_id = p_author
        )
      )
    );
$$;

revoke all on function public.can_see_status_for(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.can_see_status_for(uuid, uuid) to service_role;

commit;

-- التحقق بعد التطبيق:
--   select proname, proargnames from pg_proc
--    where proname = 'can_see_status_for';                 -- p_viewer, p_author
--   select has_function_privilege('service_role',
--     'public.can_see_status_for(uuid,uuid)', 'execute');   -- true
--   select has_function_privilege('authenticated',
--     'public.can_see_status_for(uuid,uuid)', 'execute');   -- false
--   -- من حسابين عندهم شات مشترك: الأول يشوف ميديا التاني
--   select public.can_see_status_for('<viewer uuid>', '<author uuid>'); -- true
--   -- بعد حظر في أي اتجاه: false

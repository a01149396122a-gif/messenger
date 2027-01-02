-- ============================================================
-- patch_212_status_media_visibility_parity.sql
-- ============================================================
-- التاريخ: 2027-01-02
-- السبب: «تسريب في الحالات (Status leak)» — فحص الأمان 2027-01-01، لسه شغال.
--
-- العيب: قرار «مين يشوف حالة مين» معرَّف مرتين بقاعدتين مختلفتين:
--
--   * صف الحالة — RLS على public.statuses → public.can_see_status()
--     = جمهور الخصوصية (privacy_settings.status) + محادثة مشتركة + حظر في
--       أي اتجاه + is_allowed.
--
--   * ميديا الحالة — media-read-url عبر public.can_see_status_for()
--     = النسخة الحيّة **جمهور الخصوصية بس**، من غير شرط المحادثة المشتركة.
--
--   يعني الميديا أوسع من الصف: مشاهد اتشال من المحادثة، أو اتحظر، أو أي
--   مستخدم مسموح له في التطبيق عارف مسار status/<uid>/<file> — بيفضل ياخد
--   رابط B2 موقّع (900 ثانية) لحالة لسه شغالة، والصف نفسه مش ظاهر له في
--   الـfeed. الرابط مش بيتخزن في أي صف، فالوصول بيقف لما الحالة تنتهي بس.
--
-- القاعدة الصح هي قاعدة الصف. الدليل نص الواجهة نفسه:
--   lib/features/settings/privacy_settings_screen.dart
--   «من الناس اللي بينك وبينهم محادثة، مين يشوف الحالة؟»
-- يعني شرط المحادثة المشتركة مقصود في المنتج، ومش زيادة في الـRLS.
--
-- (اتأكدت من اللايف: مفيش view بصلاحية المالك على جداول الحالات، مفيش
--  using(true)، و anon ممنوع. العيب مش في RLS — العيب في المسار التاني.)
--
-- الإصلاح: مصدر واحد للحقيقة.
--   can_see_status_for(p_viewer, p_author) = القاعدة الكاملة (هي المصدر).
--   can_see_status(p_author) = can_see_status_for(auth.uid(), p_author).
--   فمستقبلًا أي تعديل في القاعدة بيتعمل مرة واحدة، ومستحيل الاتنين يفترقوا.
--
-- جمهور الخصوصية نفسه مش معاد كتابته هنا: بيتنادى
-- can_see_profile_field_for(p_viewer, p_author, 'status') من patch_191،
-- اللي هو نسخة can_see_profile_field بمشاهد صريح (everyone/contacts/nobody
-- + حظر + is_allowed). نفس السبب اللي خلّى can_see_status_for موجودة أصلًا.
--
-- ⚠️ مفيش أي تغيير على جدول أو قيد أو trigger في الباتش ده — الدالتين بس.
--    tg_guard_message_update وجداول الرسايل مالهمش علاقة.
--
-- الصلاحيات زي ما هي: can_see_status_for لـservice_role بس (العميل ما
-- بيناديهاش؛ media-read-url هي اللي بتناديها)، وcan_see_status
-- لـauthenticated (الـRLS بتستخدمها).
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) القاعدة الكاملة: مصدر واحد للحقيقة
-- ------------------------------------------------------------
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
        -- محادثة مشتركة (نفس شرط can_see_status قبل الباتش)
        exists (
          select 1
            from public.chat_members viewer
            join public.chat_members author on author.chat_id = viewer.chat_id
           where viewer.user_id = p_viewer
             and author.user_id = p_author
        )
        -- جمهور الخصوصية + حظر في أي اتجاه + حساب مفعّل
        and public.can_see_profile_field_for(p_viewer, p_author, 'status')
      )
    );
$$;

revoke all on function public.can_see_status_for(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.can_see_status_for(uuid, uuid) to service_role;

-- ------------------------------------------------------------
-- ٢) نسخة الـRLS بتفوّض على نفس القاعدة
-- ------------------------------------------------------------
create or replace function public.can_see_status(p_author uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.can_see_status_for((select auth.uid()), p_author);
$$;

revoke all on function public.can_see_status(uuid) from public, anon;
grant execute on function public.can_see_status(uuid) to authenticated, service_role;

commit;

-- ============================================================
-- التحقق بعد التطبيق
-- ============================================================
-- ١) الدالتين بيقولوا نفس الكلام (المفروض كل الصفوف = 0):
--
--   select count(*) as disagreements
--     from public.profiles a, public.profiles v
--    where a.id <> v.id
--      and public.can_see_status_for(v.id, a.id) is distinct from (
--            exists (
--              select 1
--                from public.chat_members mv
--                join public.chat_members ma on ma.chat_id = mv.chat_id
--               where mv.user_id = v.id and ma.user_id = a.id
--            )
--            and public.can_see_profile_field_for(v.id, a.id, 'status')
--          );
--
-- ٢) مشاهد من غير محادثة مشتركة (الحالة اللي كانت بتسرّب):
--
--   select public.can_see_status_for('<viewer uuid>', '<author uuid>');
--   -- قبل: true (لو privacy_settings.status = everyone)
--   -- بعد: false
--
-- ٣) من غير ما تتغيّر رؤية الصفوف لأي حد: count(statuses) من نفس الحسابين
--    لازم يفضل زي ما هو.
--
-- ٤) ميديا حالة من حساب مش في محادثة مشتركة:
--    POST /functions/v1/media-read-url  {"path":"status/<author>/<file>"}
--   -- قبل: 200 + لينك موقّع
--   -- بعد: 403 not_allowed
--
-- ٥) صاحب الحالة لسه بياخد ميديا حالته (uid = owner) → 200.
-- ============================================================

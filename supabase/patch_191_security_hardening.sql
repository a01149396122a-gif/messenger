-- patch_191_security_hardening.sql
-- فحص أمان شامل (٢٠٢٧-٠١-٠١) — الجزء اللي اتطبّق على القاعدة اللايف.
-- اتطبّق فعلاً على mgfjceiordojeptwtspy يوم ٢٠٢٧-٠١-٠١ وأُكِّد بالاستعلام.
--
-- اللي الفحص لقاه سليم ومحتاجش تغيير:
--   * مفيش ولا جدول في public فيه RLS متعطّل (٥٣ جدول، كلهم ON).
--   * ١٥ جدول RLS مفعّل ومفيش عليهم policy = مقفولين.
--   * ١٨٩ دالة SECURITY DEFINER كلها بـ search_path مضبوط.
--   * chat-media / status-media / stickers كلهم buckets خاصة.
--   * storage.objects: ١٢ policy كلها authenticated؛ anon مالوش حاجة.
--   * خصوصية الحالة متطبّقة في التلات مسارات: statuses_select_visible،
--     status_media_bucket_read، وmedia-read-url عبر can_see_status_for.
--
-- اللي اتغيّر هنا:

-- ١) business_profiles: الـpolicies كانت مربوطة بدور `public` (يعني anon كمان).
--    الشرط auth.uid() = user_id كان بيمنع anon فعليًا، بس الأصح ربطها
--    بـauthenticated صراحةً. السلوك للمستخدمين ما اتغيّرش.
alter policy business_profiles_owner_insert on public.business_profiles to authenticated;
alter policy business_profiles_owner_update on public.business_profiles to authenticated;
alter policy business_profiles_owner_delete on public.business_profiles to authenticated;

-- ٢) can_see_profile_field_for: نفس منطق can_see_profile_field بالحرف، بس
--    بياخد المشاهد كوسيط بدل ما يقرا auth.uid().
--    السبب: edge function media-read-url بتشتغل بـservice_role، وauth.uid()
--    جوّاها null — فمش ممكن تنادي can_see_profile_field. نفس السبب اللي
--    خلّى can_see_status_for موجودة.
--    ⚠️ متغيّرش is_allowed عشان تشترط p_user = auth.uid(): can_see_status_for
--    وmedia_read_batch بينادوها بمستخدم صريح من service_role (auth.uid() = null)
--    وساعتها صور الحالات والميديا كلها هتتقفل.
create or replace function public.can_see_profile_field_for(p_viewer uuid, p_owner uuid, p_field text)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  viewer uuid := p_viewer;
  audience text;
  viewer_audience text;
begin
  if viewer is null or p_owner is null or p_field is null
     or p_field not in ('last_seen', 'profile_photo', 'about', 'status') then
    return false;
  end if;
  if viewer = p_owner then return true; end if;
  if not coalesce(public.is_allowed(viewer), false) then return false; end if;
  if exists (
    select 1 from public.blocked_users b
    where (b.blocker_id = p_owner and b.blocked_id = viewer)
       or (b.blocker_id = viewer and b.blocked_id = p_owner)
  ) then return false; end if;
  -- تماثل آخر ظهور: اللي مخبّي عند الناس مايشوفش عندهم.
  if p_field = 'last_seen' then
    select s.last_seen into viewer_audience from public.privacy_settings s where s.user_id = viewer;
    if viewer_audience is null or viewer_audience = 'nobody' then
      return false;
    elsif viewer_audience = 'contacts' then
      if not exists (select 1 from public.privacy_contacts c where c.owner_id = viewer and c.contact_id = p_owner) then
        return false;
      end if;
    end if;
  end if;
  select case p_field
           when 'last_seen' then s.last_seen
           when 'profile_photo' then s.profile_photo
           when 'about' then s.about
           when 'status' then s.status
         end
    into audience
    from public.privacy_settings s where s.user_id = p_owner;
  return case audience
           when 'everyone' then true
           when 'contacts' then exists (select 1 from public.privacy_contacts c where c.owner_id = p_owner and c.contact_id = viewer)
           else false
         end;
end;
$function$;

revoke all on function public.can_see_profile_field_for(uuid, uuid, text) from public, anon;
grant execute on function public.can_see_profile_field_for(uuid, uuid, text) to authenticated, service_role;

-- قرارات متسابة زي ما هي (اتأكدنا إنها مقصودة):
--   * profiles_select: id = auth.uid() OR is_allowed(auth.uid()) — التطبيق
--     بيدوّر على الناس بالـusername. تضييقها على المحادثات المشتركة بيكسّر البحث.
--   * username_available قابلة للتنفيذ من anon: شاشة التسجيل بتناديها قبل
--     إنشاء الحساب. سحبها من anon مش بيكسر التسجيل (الكود بيكمّل لو رجعت null)
--     بس بيشيل الفحص المبكر — فسايبينها.
--   * account_can_send بترجع true لو مفيش صف profile: مفيش مستخدم واحد في
--     القاعدة من غير profile (٠ صف)، ومفيش مسار بيحذف profile.
--   * app_config / app_remote_config / user_badges مقروءة لكل authenticated:
--     مفيها أسرار.
--   * preview-site bucket عام: فيه بناء الويب بس (٢١٦ ملف)، مفيش ميديا شات.

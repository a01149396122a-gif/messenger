-- patch_129 — تماثل «آخر ظهور» (reciprocity).
--
-- المشكلة: can_see_profile_field كانت بتبص على إعداد المالك بس. يعني واحد
-- مخبّي آخر ظهوره كان لسه شايف آخر ظهور كل الناس — مكسب من غير مقابل،
-- وده مبدأ الخصوصية في واتساب: تخبّي بتخبّي عليك.
--
-- الإصلاح: لـlast_seen بس، بنطلب كمان إن إعداد المشاهد نفسه يغطّي المالك.
-- لو المشاهد مخبّي (nobody) → يشوف false. لو 'contacts' → لازم المالك يكون
-- في قائمة المشاهد. باقي الحقول (صورة/نبذة/حالة) زي ما هي.
--
-- ملاحظة: كل مستخدم عنده صف privacy_settings من الترigger بـ'everyone'
-- (patch_060 سطر 103)، فمفيش خطر إن الصف يبقى ناقص فنخبّي عن الكل بالغلط.

begin;

create or replace function public.can_see_profile_field(p_owner uuid, p_field text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare
  viewer uuid := (select auth.uid());
  audience text;
  viewer_audience text;
begin
  if viewer is null or p_owner is null or p_field is null or p_field not in
      ('last_seen', 'profile_photo', 'about', 'status') then return false; end if;
  if viewer = p_owner then return true; end if;
  if not coalesce(public.is_allowed(viewer),false) then return false; end if;
  if exists (select 1 from public.blocked_users b
      where (b.blocker_id = p_owner and b.blocked_id = viewer)
         or (b.blocker_id = viewer and b.blocked_id = p_owner)) then return false; end if;

  -- تماثل آخر ظهور: اللي مخبّي عند الناس مايشوفش عندهم.
  if p_field = 'last_seen' then
    select s.last_seen into viewer_audience
      from public.privacy_settings s where s.user_id = viewer;
    if viewer_audience is null or viewer_audience = 'nobody' then
      return false;
    elsif viewer_audience = 'contacts' then
      if not exists (select 1 from public.privacy_contacts c
                      where c.owner_id = viewer and c.contact_id = p_owner) then
        return false;
      end if;
    end if;
  end if;

  select case p_field when 'last_seen' then s.last_seen
                       when 'profile_photo' then s.profile_photo
                       when 'about' then s.about
                       when 'status' then s.status end
    into audience from public.privacy_settings s where s.user_id = p_owner;
  return case audience when 'everyone' then true when 'contacts' then exists (
    select 1 from public.privacy_contacts c where c.owner_id = p_owner and c.contact_id = viewer
  ) else false end;
end;
$$;

revoke all on function public.can_see_profile_field(uuid,text) from public, anon, authenticated;
grant execute on function public.can_see_profile_field(uuid,text) to authenticated;

commit;

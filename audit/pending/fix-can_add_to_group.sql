-- إصلاح مقترح (متطبّقش) — `can_add_to_group`.
--
-- المشكلة: `groups_add = 'contacts'` و`privacy_contacts` فاضي (مزامنة
-- جهات الاتصال ما اتعملتش) → الدالة بترجّع false، فالمستخدم بيتشال من
-- المجموعة في صمت وهو قاصد يسمح. الفاضي معناه «مش عارف»، مش «لأ».
--
-- القاعدة الجديدة: `contacts` + صفر صفوف في `privacy_contacts` = مش عارف
-- = اسمح. `contacts` + فيه صفوف ومفيش تطابق = لأ (ده رفض مقصود).
--
-- ملاحظة: نفس السلوك ده موجود في `add_chat_member` عن طريق نفس الدالة،
-- فالإصلاح بيغطي المسارين.

create or replace function public.can_add_to_group(p_target uuid, p_adder uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_audience text;
  v_has_contacts boolean;
begin
  if p_target is null or p_adder is null then return false; end if;
  if p_target = p_adder then return true; end if;
  -- الحظر في أي اتجاه بيمنع الإضافة
  if exists (
    select 1 from public.blocked_users b
     where (b.blocker_id = p_target and b.blocked_id = p_adder)
        or (b.blocker_id = p_adder and b.blocked_id = p_target)
  ) then
    return false;
  end if;

  select groups_add into v_audience
    from public.privacy_settings where user_id = p_target;
  -- مفيش صف تفضيل = everyone (نفس افتراضي العمود)
  if v_audience is null then return true; end if;

  if v_audience = 'everyone' then return true; end if;
  if v_audience <> 'contacts' then return false; end if;  -- nobody

  -- contacts: الفاضي = «مش عارف» = اسمح. ده الفرق الوحيد عن النسخة القديمة.
  select exists (
    select 1 from public.privacy_contacts c where c.owner_id = p_target
  ) into v_has_contacts;
  if not v_has_contacts then return true; end if;

  return exists (
    select 1 from public.privacy_contacts c
     where c.owner_id = p_target and c.contact_id = p_adder
  );
end;
$$;

revoke all on function public.can_add_to_group(uuid, uuid) from public, anon;
grant execute on function public.can_add_to_group(uuid, uuid) to authenticated;

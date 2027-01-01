-- patch_114_media_set_object_bytes.sql
--
-- المشكلة: media-upload-url بيحجز المسار في media_storage_objects بالحجم اللي
-- الكلاينت قاله، وmedia-verify بيشوف الحجم الحقيقي بـHEAD — بس مفيش أي حاجة
-- بتكتب الحجم الحقيقي في الصف. يعني لو الكلاينت قال 1KB ورفع 14MB، الحساب
-- بيفضل محسوب 1KB، والفرق بيتراكم على used_bytes وعلى نسبة الـ80%.
--
-- الحل: دالة واحدة بتكتب الحجم الحقيقي في الصف وبتعدّل used_bytes للحساب
-- بالفرق، في نفس الترانزاكشن (بـfor update على صف الحساب) عشان مفيش race
-- بين نداءين متوازيين.
--
-- الدالة التانية هنا (`media_release_slot_if_stale`) بتفك حجز لملف مرفعش،
-- بعد مهلة لينك الرفع بس — سبب وجودها في نفس الباتش إن media-verify محتاجها
-- في نفس التغيير (شرحها تحت).
--
-- مفيش تغيير في أي عمود ولا في أي دالة موجودة؛ دوال جديدة بس.
-- آمنة تتشغّل أكتر من مرة (create or replace).
--
-- p_bytes = null معناها "مش عارف الحجم"، مش صفر: لو اتفسّرت صفر، الحجم
-- المسجّل بيتصفّر والمساحة المستخدمة تترجّع للحساب والملف لسه موجود. في الحالة
-- دي الدالة بترجع null ومابتلمسش حاجة.
--
-- ترتيب الأقفال: media_storage_objects (صف المسار) وبعده media_storage_accounts.
-- ده نفس ترتيب media_release_slot وmedia_release_slots، فالنداءين مايتصادموش
-- على نفس المسار. (media_reserve_slot بيمشي بالعكس — ملاحظة مسجّلة في الـPR.)

begin;

create or replace function public.media_set_object_bytes(p_path text, p_bytes bigint)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_slot smallint;
  v_old bigint;
  v_new bigint;
  v_delta bigint;
begin
  if p_bytes is null then
    -- من غير حجم معروف مفيش تعديل: صفر كان بيصفّر الملف ويرجّع مساحته.
    return null;
  end if;

  v_new := greatest(p_bytes, 0);

  select slot, bytes into v_slot, v_old
    from public.media_storage_objects
   where path = p_path
   for update;

  if not found then
    -- مسار قديم مالوش صف: مفيش حجز نعدّله.
    return null;
  end if;

  if v_old = v_new then
    return v_new;
  end if;

  v_delta := v_new - coalesce(v_old, 0);

  update public.media_storage_objects set bytes = v_new where path = p_path;

  update public.media_storage_accounts
     set used_bytes = greatest(used_bytes + v_delta, 0),
         updated_at = now()
   where slot = v_slot;

  return v_new;
end;
$$;

revoke all on function public.media_set_object_bytes(text, bigint) from public, anon, authenticated;
-- media-verify بيناديها بمفتاح service_role: من غير الـgrant ده الـrevoke اللي
-- فوق بيشيل الصلاحية اللي كانت جاية من public، والنداء بيرجع 42501.
grant execute on function public.media_set_object_bytes(text, bigint) to service_role;

-- ===== فك حجز بايت مرفعش =====
-- media-verify بينادي verify بعد الرفع. لو رجع 404 (مفيش ملف)، فك الحجز على طول
-- كان بيفتح حلقة: احجز، نادي verify قبل الرفع، الحجز يتفك، ارفع باللينك اللي لسه
-- صالح → أوبجكت على B2 من غير حجز ولا حساب مساحة (والمسار بيضيع من الحساب
-- الصحيح لو كان على غير الحساب الأول).
-- الحل: الفك بس بعد TTL_SECONDS (نفس مهلة لينك الرفع)، والفحص والفك في
-- ترانزاكشن واحدة عشان مفيش فجوة بين قراءة العمر والفك.
-- ترتيب الأقفال زي media_release_slot: صف المسار الأول وبعده صف الحساب.

create or replace function public.media_release_slot_if_stale(p_path text, p_min_age_seconds integer)
returns smallint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_slot  smallint;
  v_bytes bigint;
  v_age   double precision;
begin
  select slot, bytes, extract(epoch from (now() - created_at))
    into v_slot, v_bytes, v_age
    from public.media_storage_objects
   where path = p_path
   for update;

  if v_slot is null then
    return null;
  end if;

  -- حجز لسه في مهلة الرفع: بنسيبه.
  if v_age is null or v_age <= greatest(coalesce(p_min_age_seconds, 0), 0) then
    return null;
  end if;

  delete from public.media_storage_objects where path = p_path;

  update public.media_storage_accounts
     set used_bytes = greatest(used_bytes - coalesce(v_bytes, 0), 0),
         updated_at = now()
   where slot = v_slot;

  return v_slot;
end;
$$;

revoke all on function public.media_release_slot_if_stale(text, integer) from public, anon, authenticated;
grant execute on function public.media_release_slot_if_stale(text, integer) to service_role;

commit;

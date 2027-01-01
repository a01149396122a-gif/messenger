-- patch_121_media_reserve_slot_same_path.sql
--
-- مشكلة تانية في ترتيب الأقفال، غير اللي patch_115 صلّحها.
--
-- patch_115 نقلت الأقفال لترتيب objects ← accounts، بس سابت خطوة حذف صف
-- المسار **قبل** الـadvisory lock:
--
--   delete from media_storage_objects where path = p_path   -- ١
--   perform pg_advisory_xact_lock(...)                      -- ٢
--   insert into media_storage_objects ...                   -- ٥
--
-- رفعتين متوازيتين لنفس المسار (دبل تاب، أو جهازين، أو إعادة محاولة بعد
-- مهلة) الاتنين بيعملوا الحذف في نفس اللحظة ومالاقيينش صف، فمفيش أي حاجة
-- بتسلسلهم قبل الـinsert. التاني بياخد 23505 (duplicate key) على الـprimary key.
--
-- اللي بيحصل بعد كده في media-upload-url: أي error من الـRPC بيتفسّر كـ«جدول
-- الحسابات مش جاهز»، فالرفع بيكمل على الحساب الأول من غير أي حجز. يعني أوبجكت
-- على B2 من غير صف في media_storage_objects: media_set_object_bytes مش هيلاقي
-- صف يعدّله، فالملف بيتحسب صفر في used_bytes، والحساب بيمتلّي بهدوء لحد ما
-- الرفع يبدأ يفشل بـstorage_cap_exceeded من غير سبب ظاهر.
--
-- الإصلاح: الـadvisory lock بيتاخد الأول (هو مش قفل صف، فمش داخل في ترتيب
-- objects ← accounts)، وبعده حذف صف المسار. كده رفعتين على نفس المسار
-- بيتسلسلوا، والتانية بتشوف حجز الأولى وتفضّيه قبل ما تحجز من جديد — نفس
-- السلوك المقصود في patch_115، بس من غير 23505.
--
-- ترتيب الأقفال بعد التغيير لكل الدوال: advisory (اختياري، reserve بس) ←
-- media_storage_objects ← media_storage_accounts. مفيش دالة بتاخد
-- media_storage_accounts قبل media_storage_objects، فمفيش دورة.
--
-- مفيش تغيير في التوقيع ولا في اللي بترجّعه. آمن يتشغّل أكتر من مرة.
-- التراجع: إعادة تعريف الدالة من patch_115 زي ما هي.

begin;

create or replace function public.media_reserve_slot(
  p_path  text,
  p_bytes bigint,
  p_cap   bigint,
  p_slots smallint[] default null
)
returns smallint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_slot      smallint;
  v_old_slot  smallint;
  v_old_bytes bigint;
  v_bytes     bigint := greatest(coalesce(p_bytes, 0), 0);
  v_cap       bigint := greatest(coalesce(p_cap, 0), 0);
begin
  if p_path is null or p_path = '' then
    return null;
  end if;

  -- 1) قفل التوزيع الأول: اختيار الحساب + تعديل used_bytes + أي حجز لنفس
  -- المسار بيتسلسلوا. قفل ترانزاكشن، بيتفك مع الـcommit.
  perform pg_advisory_xact_lock(hashtextextended('media_storage_accounts_alloc', 0));

  -- 2) صف المسار (بعد القفل، عشان رفعتين على نفس المسار ما يتصادموا على الـPK).
  delete from public.media_storage_objects
   where path = p_path
  returning slot, bytes into v_old_slot, v_old_bytes;

  -- 3) خصم حجم الحجز القديم من حسابه.
  if v_old_slot is not null then
    update public.media_storage_accounts
       set used_bytes = greatest(used_bytes - coalesce(v_old_bytes, 0), 0),
           updated_at = now()
     where slot = v_old_slot;
  end if;

  -- 4) اختيار الحساب. v_cap = 0 معناها مفيش سقف.
  select a.slot
    into v_slot
    from public.media_storage_accounts a
   where not a.disabled
     and (p_slots is null or a.slot = any (p_slots))
     and (v_cap = 0 or a.used_bytes + v_bytes <= v_cap)
   order by a.used_bytes asc, a.slot asc
   limit 1;

  if v_slot is null then
    return null;
  end if;

  -- 5) الحجز الجديد.
  insert into public.media_storage_objects (path, slot, bytes)
  values (p_path, v_slot, v_bytes);

  update public.media_storage_accounts
     set used_bytes = used_bytes + v_bytes,
         updated_at = now()
   where slot = v_slot;

  return v_slot;
end;
$$;

revoke all on function public.media_reserve_slot(text, bigint, bigint, smallint[]) from public, anon, authenticated;
grant execute on function public.media_reserve_slot(text, bigint, bigint, smallint[]) to service_role;

commit;

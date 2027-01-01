-- patch_115_reserve_slot_lock_order.sql
--
-- تصحيح ترتيب الأقفال في media_reserve_slot (patch_083).
--
-- patch_083 كتبت الدالة بحيث أول حاجة بتلمس صف الحساب:
--   update public.media_storage_accounts a ... from public.media_storage_objects o
-- وبعد كده بتلمس صف المسار (delete/insert). باقي الدوال — media_release_slot،
-- media_release_slots، media_set_object_bytes (patch_114) — بتمسك صف المسار الأول
-- وبعده صف الحساب.
--
-- الترتيبين المتعاكسين بيفتحوا deadlock: نداء reserve على مسار بينما verify أو
-- release شغالين على نفس المسار (إعادة رفع ملف) — واحد ماسك الحساب ومستني
-- المسار، والتاني ماسك المسار ومستني الحساب.
--
-- الإصلاح: كل الدوال بتمشي media_storage_objects ثم media_storage_accounts.
-- جوه media_reserve_slot الترتيب بقى:
--   1) delete من media_storage_objects returning slot, bytes  (نفس المسار = إعادة رفع)
--   2) pg_advisory_xact_lock بتاع التوزيع
--   3) خصم used_bytes من الحساب القديم
--   4) اختيار الحساب (used_bytes + p_bytes <= p_cap)
--   5) insert في objects، وبعدها زيادة used_bytes
--
-- الـadvisory lock بيخلي اختيار الحساب وتحديث used_bytes متسلسلين: من غيره
-- رفعتين متوازيتين ممكن تقرا الاتنين نفس used_bytes وتختار نفس الحساب، والاتنين
-- يعدّوا الـp_cap.
--
-- مفيش تغيير في توقيع الدالة ولا في اللي بترجّعه.
-- آمنة تتشغّل أكتر من مرة (create or replace)، والصلاحيات بتفضل زي ما هي.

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

  -- 1) صف المسار الأول (تصحيح patch_083 اللي كان بيبدأ بالحساب). نفس المسار
  -- اترفع قبل كده: بناخد حجزه القديم ونفضّيه عشان مايتحسبش مرتين.
  delete from public.media_storage_objects
   where path = p_path
  returning slot, bytes into v_old_slot, v_old_bytes;

  -- 2) قفل التوزيع: اختيار الحساب + تعديل used_bytes بيتسلسلوا، فمفيش رفعتين
  -- متوازيتين بيعدّوا الـcap. قفل ترانزاكشن، بيتفك مع الـcommit.
  perform pg_advisory_xact_lock(hashtextextended('media_storage_accounts_alloc', 0));

  -- 3) خصم حجم الحجز القديم من حسابه.
  if v_old_slot is not null then
    update public.media_storage_accounts
       set used_bytes = greatest(used_bytes - coalesce(v_old_bytes, 0), 0),
           updated_at = now()
     where slot = v_old_slot;
  end if;

  -- 4) اختيار الحساب. v_cap = 0 معناها مفيش سقف (زي patch_083).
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

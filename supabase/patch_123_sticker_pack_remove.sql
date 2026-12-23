-- patch_123_sticker_pack_remove.sql
-- حذف حزمة ملصقات من عند المستخدم. NOT APPLIED — الملف بس، للمراجعة
-- والتطبيق من وكيل Supabase.
--
-- الشكل:
--   * صف `user_sticker_packs` بتاع المستدعي بيتشال — الحزمة بتختفي من شيت
--     الملصقات بتاعه، وبس.
--   * لو المستدعي هو مالك الحزمة (`sticker_packs.owner_id = auth.uid()`)
--     ومسح صف التركيب الأخير، بنعمل soft-delete على الحزمة نفسها
--     (`deleted_at = now()`). الحزمة مش بتتلمس لو فيه حد تاني لسه مركّبها،
--     عشان حذفها من عند المالك ما يخفيهاش من عند غيره لو الحزم بقت
--     قابلة للمشاركة يوم من الأيام.
--   * ملفات التخزين **ممنوعة من المسح**: الرسايل القديمة والمفضلة بتقرا
--     الملف من مساره (التعليق في `chat_screen.dart` عند `_stickerBubble`)،
--     فحذف الملف بيكسر ملصقات اتبعتت خلاص. عشان كده الدالة دي مش بتلمس
--     `storage.objects` ولا صفوف `stickers`.
--   * سياسة القراءة على البكت (`stickers_read` في patch_023) مبنية على
--     `bucket_id = 'stickers'` بس — مش على وجود صف في `user_sticker_packs`
--     ومش على `deleted_at` — فالـsoft-delete مش بيرجّع 403 على ملصق قديم.
--     أي فلتر لـ`deleted_at` مكانه استعلام مكتبة الملصقات في الكلاينت،
--     مش هنا.
--   * `deleted_at` مش موجود في patch_023 (الأعمدة هناك: id, owner_id, name,
--     publisher, tray_path, animated, created_at)، و`sort_order` كمان مش
--     موجود — ترتيب الملصقات في `stickers.position`. العمود بيتضاف هنا لو
--     مش موجود.
--
-- آمن يتشغّل أكتر من مرة: `add column if not exists` + `create or replace`،
-- والدالة نفسها idempotent (نداء تاني بيمسح صفر صفوف وبيعدّي).

begin;

-- ------------------------------------------------------------
-- ١) عمود الحذف الناعم
-- ------------------------------------------------------------
alter table public.sticker_packs
  add column if not exists deleted_at timestamptz;

comment on column public.sticker_packs.deleted_at is
  'وقت حذف المالك للحزمة. null = موجودة. الحذف ناعم: ملفات التخزين وصفوف '
  'stickers بتفضل، عشان الملصقات اللي اتبعتت في رسايل تفضل تتعرض.';

-- قايمة الحزم الحيّة للمالك: الفهرس الجزئي بيغطي الاستعلام اللي بيستثني
-- المحذوف، والفهرس القديم (sticker_packs_owner_idx) بيفضل زي ما هو.
create index if not exists sticker_packs_owner_live_idx
  on public.sticker_packs (owner_id)
  where deleted_at is null;

-- ------------------------------------------------------------
-- ٢) الدالة
-- ------------------------------------------------------------
create or replace function public.remove_user_sticker_pack(p_pack uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then
    raise exception 'not signed in';
  end if;
  if p_pack is null then
    raise exception 'pack id required';
  end if;

  -- ١) التركيب بتاعي أنا بس. صفوف حد تاني مش بتتلمس (الـRLS بيمنعها أصلاً،
  --    والشرط هنا صريح عشان الدالة security definer).
  delete from public.user_sticker_packs usp
   where usp.pack_id = p_pack
     and usp.user_id = v_me;

  -- ٢) الحزمة نفسها: soft-delete للمالك بس، وبس لو مفيش حد لسه مركّبها.
  --    الشرط `not exists` هو الحارس: دلوقتي كل الحزم شخصية فبيعدّي دايماً،
  --    لكن لو الحزم بقت مشتركة، حذف المالك مش هيخفيها من عند المستخدمين
  --    التانيين اللي مركّبينها.
  update public.sticker_packs p
     set deleted_at = now()
   where p.id = p_pack
     and p.owner_id = v_me
     and p.deleted_at is null
     and not exists (
       select 1
         from public.user_sticker_packs usp
        where usp.pack_id = p.id
     );

  -- مفيش حذف للملفات ولا لصفوف stickers — ده مقصود.
end;
$$;

revoke all on function public.remove_user_sticker_pack(uuid) from public, anon;
grant execute on function public.remove_user_sticker_pack(uuid) to authenticated;

commit;

-- التحقق بعد التطبيق:
--   select column_name from information_schema.columns
--    where table_name = 'sticker_packs' and column_name = 'deleted_at';  -- صف واحد
--   -- كعميل عادي (authenticated):
--   select public.remove_user_sticker_pack('<pack>');
--   select count(*) from public.user_sticker_packs where pack_id = '<pack>';  -- 0
--   select deleted_at is not null from public.sticker_packs where id = '<pack>';
--   -- anon:
--   select public.remove_user_sticker_pack('<pack>');  -- permission denied

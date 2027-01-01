-- ============================================================
-- patch_200_stickers_content_hash_ROLLBACK.sql
-- رجوع patch_200: بيشيل الـindex والعمود اللي الباتش ضافهم.
--
-- ⚠️ مش بيلمس بيانات حد غير عمود `content_hash` (بصمة محتوى الملصق).
-- لو العمود فيه قيم، الرجوع بيرميها — استخدمه بس لو الإضافة كسرت حاجة.
-- ============================================================

begin;

drop index if exists public.stickers_pack_hash_idx;

alter table public.stickers
  drop column if exists content_hash;

commit;

-- patch_200_stickers_content_hash.sql
-- عمود كان **لايف بس** ومفيش ليه patch في الريبو (اتلقى في فحص ٢٠٢٧-٠١-٠١).
--
-- القيمة الحالية على القاعدة: text، nullable، من غير default،
-- وعليه index: stickers_pack_hash_idx (pack_id, content_hash).
-- ⚠️ يتسجل في schema_migrations زي أي patch تاني.

alter table public.stickers add column if not exists content_hash text;

create index if not exists stickers_pack_hash_idx
  on public.stickers using btree (pack_id, content_hash);

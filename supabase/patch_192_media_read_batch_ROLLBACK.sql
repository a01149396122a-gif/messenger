-- ============================================================
-- patch_192_media_read_batch_ROLLBACK.sql
-- رجوع patch_192 (`media_read_batch` بتاعة functions/media-read-url).
--
-- ⚠️ الدالة كانت لايف بس قبل الباتش. الرجوع بيمسحها، فالـedge function
-- بترجع للمسار القديم (نداء لكل مسار) — أبطأ، ومش مكسور.
-- ============================================================

begin;

drop function if exists public.media_read_batch(uuid, text[]);

commit;

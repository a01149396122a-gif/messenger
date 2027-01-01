-- patch_125_messages_media_path_index.sql
--
-- المشكلة: مسار الميديا هو مفتاح البحث في مكانين على مسار كل رفع/قراءة:
--
--   ١) تريجر messages_guard_media_path (patch_117) — BEFORE INSERT، بيدوّر على
--      رسالة حيّة بنفس metadata->>'path' أو metadata->>'thumb' في كل إدخال
--      رسالة فيها مسار.
--   ٢) سياسة chat_media_select_forwarded (patch_088/patch_117) — نفس البحث
--      لكل قراءة أوبجكت من chat-media.
--
-- patch_118 (وpatch_023 قبله) بيدّعوا إن فيه فهرس على
-- messages ((metadata ->> 'path')). مفيش: القاعدة الحيّة فيها ١٢ فهرس على
-- public.messages ومفيش واحد فيهم بيذكر metadata (اتأكدنا 2026-12-23). يعني
-- الاتنين بيدفعوا seq scan. على ١٦٤٥ رسالة ده مجاني؛ مع النمو بيبقى تكلفة
-- حقيقية على كل إرسال ميديا وكل عرض صورة.
--
-- الإصلاح: فهرسين على التعبيرين اللي بيتفلتر بيهم فعلًا. الـthumb فهرس جزئي
-- لأن معظم الرسائل مالهاش thumb.
--
-- آمن يتشغّل أكتر من مرة (if not exists). التراجع:
--   drop index if exists public.messages_media_path_idx;
--   drop index if exists public.messages_media_thumb_idx;

begin;

create index if not exists messages_media_path_idx
  on public.messages ((metadata ->> 'path'));

create index if not exists messages_media_thumb_idx
  on public.messages ((metadata ->> 'thumb'))
  where metadata ? 'thumb';

commit;

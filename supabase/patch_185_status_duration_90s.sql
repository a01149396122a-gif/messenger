-- ============================================================
-- patch_185_status_duration_90s.sql
-- DATE:       2026-12-31
-- STATUS:     DRAFT — جاهز، مش متطبّق
-- DEPENDS_ON: patch_037_statuses
-- TOUCHES:    public.statuses (قيد statuses_duration_check)
-- ROLLBACK:   patch_185_status_duration_90s_ROLLBACK.sql
-- ============================================================
--
-- ليه: سقف فيديو الحالة في واتساب أندرويد ٩٠ ثانية
-- (https://faq.whatsapp.com/643144237275579/?cms_platform=android)،
-- وعندنا كان ٦٠ في القيد ده وفي `statusVideoMaxMs` في العميل. يعني أي فيديو
-- من ٦١ لـ٩٠ ثانية كان بيترفض عندنا ومقبول في واتساب.
--
-- التغيير ده بيوسّع القيد لـ٩٠٬٠٠٠ms وبس. مش بيلمس أي عمود ولا سياسة ولا
-- grant، ومش بيسمح بمدة أكبر من ٩٠.
--
-- الترتيب: يتطبّق على قاعدة staging قبل ما نسيب العميل يبعت ٦١–٩٠. لو
-- العميل اتحدّث الأول، الفيديو الطويل هيرجع 23514 (check violation) عند
-- حفظ الصف بعد رفع ناجح — يعني رفع مهدور ورسالة فشل للمستخدم.
--
-- آمن يتنفّذ أكتر من مرة (drop constraint if exists + add).
-- ============================================================

begin;

alter table public.statuses drop constraint if exists statuses_duration_check;
alter table public.statuses add constraint statuses_duration_check
  check (duration_ms is null or duration_ms between 0 and 90000);

commit;

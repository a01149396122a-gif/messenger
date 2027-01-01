-- patch_113_call_ring_ack.sql
--
-- المشكلة: المتصل كان بيكتب «بيرن…» من أول لحظة، قبل ما جهاز المستلم يرن
-- فعلًا. كتابة صف المكالمة وإرسال الـoffer معناهم إن الطلب اتبعت، مش إن
-- حد رن على الجهاز التاني (الإشعار ممكن يتأخر أو يتوه، والتطبيق هناك ممكن
-- يكون بيجهّز أو مش قادر يعرض المكالمة).
--
-- الإصلاح: نوع إشارة جديد `ringing` في `call_signals`. جهاز المستلم بيبعته
-- أول ما شاشة المكالمة تظهر عنده فعلاً، والمتصل بيحوّل حالته من
-- «جاري الاتصال…» لـ«بيرن…» لما الإشارة دي توصل (بث فوري، ولو ضاع
-- فالقراءة الدورية من الجدول بتلقطها).
--
-- التغيير الوحيد: توسيع قيد `kind` على الجدول. مفيش أعمدة ولا صلاحيات ولا
-- أسماء أحداث بتتغيّر، وتريجر البث (patch_096) بيبعت `new.kind` زي ما هو،
-- فالإشارة الجديدة بتتبث من غير أي تعديل تاني.
--
-- آمن يتشغّل أكتر من مرة (drop if exists + add).
--
-- لو الباتش ما اتشغّلش: إرسال الإشارة بيرجع خطأ قيد (23514) والعميل
-- بيتجاهله — المتصل يفضل على «جاري الاتصال…» لحد ما الطرف التاني يرد،
-- والمكالمة نفسها مابتتأثرش. يعني التراجع الآمن = تنفيذ الـrollback تحت.
--
-- التراجع:
--   begin;
--   alter table public.call_signals drop constraint if exists call_signals_kind_check;
--   alter table public.call_signals add constraint call_signals_kind_check
--     check (kind in ('offer','answer','ice','bye'));
--   commit;

begin;

alter table public.call_signals
  drop constraint if exists call_signals_kind_check;

alter table public.call_signals
  add constraint call_signals_kind_check
  check (kind in ('offer','answer','ice','bye','ringing'));

commit;

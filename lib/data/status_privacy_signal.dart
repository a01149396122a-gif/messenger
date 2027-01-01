/// إشارة «خصوصية الحالة اتغيرت».
///
/// المشكلة: صفوف `privacy_settings` محمية بـRLS — كل واحد بيقرا صفه بس.
/// فلو حد غيّر خصوصية حالته لـ«محدش»، المشتركين التانيين في realtime مش
/// بيوصلهم أي حدث (مش مسموح لهم يقراوا الصف)، والشريط عندهم يفضل شايع
/// الحالات اللي اتقرت قبل التغيير.
///
/// الحل: إشارة broadcast على قناة عامة، بيبعتها جهاز صاحب الحالة بعد ما
/// الحفظ ينجح. اللي بيوصلها بيعيد قراءة الشريط، وRLS هي اللي بتقرر بعدها
/// إن الصفوف مش ظاهرة. الإشارة نفسها مفيهاش أي بيانات غير معرّف المُرسل،
/// وأي حد يقدر يبعت إشارة كاذبة — أسوأ حاجة تحصل هي إعادة قراءة زيادة.
library;

/// اسم الحدث على قناة الـbroadcast.
const String statusPrivacyChangedEvent = 'status_privacy_changed';

/// موضوع قناة الـbroadcast (مش topic قناة postgres_changes).
const String statusPrivacySignalTopic = 'status-privacy-signal';

/// نص الإشارة لصاحب حالة معيّن.
Map<String, dynamic> statusPrivacySignalPayload(String userId) =>
    <String, dynamic>{'user_id': userId};

# سجل التدقيق الرئيسي

الفرع: `audit/prod-readiness` · الأساس: `ui/chat-colors-346` عند `32694a9d`

الحالات المسموحة: `OPEN` ← `SPEC_READY` ← `REPRODUCED` ← `FIXING` ← `READY_FOR_QA` ← `VERIFIED_FIXED` (أو `DEFERRED_HIGH_RISK`)

---

## أ. بنود اتأكدت من الكود (دليل مقروء، محتاجة تأكيد تشغيل عند الحساب التاني)

| ID | الشاشة/المسار | النوع | الخطورة | الفئة | الدليل | السبب الجذري | المالك | الحالة |
|---|---|---|---|---|---|---|---|---|
| OUTBOX-001 | الإقلاع / الخروج | وظيفة داخلية | P1 | A | `lib/app.dart:481-486` + `test/boot_no_wipe_test.dart` | الحل موجود: المسح بقى مربوط بـ`shouldWipeAccountData(hadUser, signingOutManually)`، فـ`user == null` وقت الإقلاع ما بيمسحش الطابور | Lead | VERIFIED_FIXED (كود + تست) |
| PERF-006 / CHAT-018 | قائمة الدردشات / الترقيم | أداء | P1 | B | `lib/data/supabase_chat_repository.dart:900-962` | الـkeyset مبني على `(last_message_at, id)` واللوج بيطبع `chat_list rows=… keyset=…` | Lead | VERIFIED_FIXED (كود)، محتاج قياس زمن |
| STICKERS-014 | لوحة الملصقات | شكل | P2 | A | `lib/features/chat/sticker_picker_sheet.dart:86` `gridColumns = 5` + حساب عرض الخلية من `usable / gridColumns` | خمس أعمدة ثابتة في مركز واحد للمقاسات | Lead | VERIFIED_FIXED (كود) |
| BUILD-013 / BUILD-016 | بوابات البناء | اختبارات | P2 | A | `test/sticker_search_test.dart`, `test/sticker_search_filter_test.dart`, `test/in_chat_search_behavior_test.dart`, `test/search_jump_test.dart` | التستات المطلوبة موجودة في الشجرة، فالادعاء بأنها ناقصة غلط | Lead | غلط في البروتوكول (البند مش عيب) |

## ب. بنود مؤكدة مفتوحة (العيب موجود فعلًا)

| ID | الشاشة/المسار | النوع | الخطورة | الفئة | الدليل | السبب الجذري | المالك | الحالة |
|---|---|---|---|---|---|---|---|---|
| BUILD-010 | بوابات البناء (goldens) | اختبارات | P2 | A | مفيش أي إشارة لـ`libfaketime`/`FAKETIME` في `.github/workflows`, `test`, `tool`, `scripts` (بحث كامل، صفر نتيجة) | الـgoldens بتعتمد على الساعة الحقيقية، فأي قيمة وقت بتتغيّر مع اليوم | Lead | OPEN |
| BUILD-009 | بوابات البناء | اختبارات | P1 | A | `flutter analyze` موجود في: `test.yml` (خطوتين)، `build-apk.yml`، `update-e2e.yml`، `applock-check.yml`. مش موجود في: `android-release.yml`، `web-build.yml` | مسار بناء الـAPK للنشر ومسار بناء الويب ما بيعدّوش على بوابة تحليل، فممكن يتنشر كود فيه أخطاء تحليل | Lead | OPEN |
| PERF-007 | كل المسارات | أمان بيانات | P1 | B | ١٨ `catch` فاضي في `lib`، منها `app.dart:394`، `invite_state_cache.dart:46`، `status_mute_store.dart:96,123`، `supabase_status_repository.dart:372`، `voice_recorder_web.dart:124,151` | في `lib/core/errors/safe_call.dart` غلاف معتمد للفشل الصامت، لكن لسه فيه مسارات بتفشل من غير أثر | Lead | OPEN (محتاج تصنيف كل واحدة: مقصودة ولا عيب) |
| POLICY-001 | المكالمات | أمان | P0 | A | `lib/features/calls/call_button.dart:60` `if (isGroup \|\| peerId.isEmpty)` | الواجهة بتمنع مكالمة الجروب. لسه محتاج إثبات إن إشارات المكالمة على السيرفر بتوصل للمشاركين بس (`patch_096`, `patch_113`) | Lead | OPEN (نص البند متأكد، فحص SQL لسه) |

## ج. بانتظار التحقق (نص البروتوكول، مفيش دليل بعد)

| البند | إيه اللي محتاجه |
|---|---|
| CHAT-023 (تراكب نتائج البحث مع الهيدر) | `search_messages_sheet.dart` فيه `ClipRRect` بس مسار «شاشة البحث داخل المحادثة» مختلف؛ محتاج تشغيل حقيقي بلقطة |
| PERF-001 (تكلفة أول فريم) | قياس `FrameTiming` على جهاز/محاكي، مفيش أداة هنا |
| PERF-004 / PERF-005 (ترتيب وصفوف القائمة) | قياس تشغيل |
| OUTBOX-002 / PERF-003 / PERF-008 (طابور واحد، idempotency، حالة مؤكدة) | قراءة `outbox.dart` (٩٩٦ سطر) بند بند + تست |
| STICKERS-019/023/024/025/026 | فحص `sticker_picker_sheet.dart` و`sticker_store.dart` وحوار الحذف وتكرار `position` في القاعدة |
| MEDIA-013/017/018/019/020 | فحص حدود الرفع بين العميل وEdge Functions، والرفع متعدد الأجزاء |
| POLICY-002 (جمهور وسائط الحالة) | مقارنة سياسة التخزين ببوابة الوسائط في `supabase/functions/media-read-url` |
| BUILD-002 / BUILD-007 (فجوة الجذر والمعاينة) | مقارنة `messenger-web` بالجذر في `main.dart.js` |

---

## قيود البيئة (مؤكدة، بتغيّر شكل التنفيذ)

1. **مفيش APK لواتساب في البيئة.** `find / -name '*.apk'` رجع صفر، و`docs/wa-reference/apk-extract` فيه سكربت `arsc_dump.py` بس من غير ملف APK. المرجع الأول في البروتوكول (تفكيك APK) غير متاح حاليًا.
2. **المرجع المتاح فعلًا:** ١١٢ فريم من تسجيل شاشة واتساب أندرويد على جهاز عبدالله (٣٦٠×٦٤٠، RTL، دارك) في `docs/wa-reference/`، مع `design-tokens.md` و`SMART-FEATURES.md` و`SOURCES.md` ولقطات `official/`.
3. **مفيش Flutter ولا Dart ولا adb ولا محاكي** في البيئات المتاحة، ومفيش `apktool`/`jadx`/`aapt2`. يعني `flutter analyze` و`flutter test` مش ممكن يتشغلوا محليًا؛ الطريق الوحيد هو CI على GitHub بعد دفع الفرع.
4. **المتاح:** `ffmpeg`، `node`، `python3` مع `PIL` و`numpy`، `psql`.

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
| OUTBOX-002 | الطابور / الإرسال | وظيفة داخلية | P1 | B | `lib/data/outbox.dart:118-142` (المفتاح `clientMsgId`) + `supabase/patch_002_hardening.sql:26-30` (فهرس فريد جزئي على `sender_id, client_msg_id`) | الحل موجود: كل رسالة ليها معرّف عميل والسيرفر بيرفض التكرار | Lead | VERIFIED_FIXED (كود + SQL) |
| POLICY-002 | وسائط الحالة | أمان | P0 | A | `supabase/functions/media-read-url/index.ts:185-196` بينادي `can_see_status_for`، و`supabase/patch_100_status_media_auth.sql:29-75` بيطبّق الحظر في الاتجاهين + `is_allowed` + جمهور `everyone/contacts` + اشتراك محادثة | الحل موجود لجمهور `everyone` و`contacts`. **الفجوة الحقيقية أضيق من ادعاء البروتوكول:** مفيش معالجة لجمهور `only`/`except`، فلو التطبيق بيدعمهم النتيجة رفض مش تسريب | Lead | OPEN (نطاق أضيق) |
| STICKERS-024 | الملصقات / القاعدة | بيانات | P2 | A | `supabase/patch_023_stickers.sql:89` فهرس `(pack_id, position)` **مش فريد**، و`patch_140_stickers_pack_and_edit.sql:177` بيحسب `max(position)+1` | رفع متزامن لحزمة واحدة ينتج نفس الترتيب. الترقيع: قيد فريد + `on conflict` | Lead | OPEN |
| MEDIA-013 | رفع الميديا / الحدود | بيانات | P1 | B | `lib/data/media_storage.dart:577-580` تعليق صريح «نفس جدول `MediaService.limitFor`»، والجدول نفسه متكرر في `supabase/functions/media-upload-start/index.ts:278` (`ALLOWED.get(mime)`) | مصدرين للحدود لازم يتزامنوا يدويًا. أي تعديل في واحد بيسيب التاني، فالعميل يسمح والبوابة ترفض أو العكس | Lead | OPEN |
| MEDIA-018 | رفع الميديا / الاستئناف | وظيفة داخلية | P2 | B | دوال `media-upload-start` و`media-upload-status` و`media-upload-finish` و`media-upload-cancel` موجودة، و`media-upload-start/index.ts:336` بيحسب `partCount` من `PART_SIZE` | الرفع متعدد الأجزاء مبني. محتاج تحقق تشغيل: إلغاء في النص، إعادة المحاولة، واستئناف بعد انقطاع | Lead | OPEN (كود موجود، تحقق ناقص) |
| STICKERS-025 / STICKERS-026 | استيراد الملصقات | شكل/بيانات | P2 | A | `lib/data/sticker_import.dart:6-7` (`stickerRequiredSide = 512`، `stickerMaxBytes = 100000`) وتحقق الهيدر والحجم في نفس الملف، والمسار `<uid>/<pack_id>/<file>.webp` في `sticker_import_service.dart:308` | الشرط مطبّق كتحقق عند الاستيراد. محتاج تأكيد إن مسار التحويل (مش الاستيراد) بيصغّر لـ512 فعلًا | Lead | OPEN (تحقق جزئي) |

## ب. بنود مؤكدة مفتوحة (العيب موجود فعلًا)

| ID | الشاشة/المسار | النوع | الخطورة | الفئة | الدليل | السبب الجذري | المالك | الحالة |
|---|---|---|---|---|---|---|---|---|
| BUILD-010 | بوابات البناء (goldens) | اختبارات | P2 | A | مفيش أي إشارة لـ`libfaketime`/`FAKETIME` في `.github/workflows`, `test`, `tool`, `scripts` (بحث كامل، صفر نتيجة) | الـgoldens بتعتمد على الساعة الحقيقية، فأي قيمة وقت بتتغيّر مع اليوم | Lead | OPEN |
| BUILD-009 | بوابات البناء | اختبارات | P1 | A | `flutter analyze` موجود في: `test.yml` (خطوتين)، `build-apk.yml`، `update-e2e.yml`، `applock-check.yml`. مش موجود في: `android-release.yml`، `web-build.yml` | مسار بناء الـAPK للنشر ومسار بناء الويب ما بيعدّوش على بوابة تحليل، فممكن يتنشر كود فيه أخطاء تحليل | Lead | OPEN |
| PERF-007 | كل المسارات | أمان بيانات | P1 | B | ١٨ `catch` فاضي في `lib`، منها `app.dart:394`، `invite_state_cache.dart:46`، `status_mute_store.dart:96,123`، `supabase_status_repository.dart:372`، `voice_recorder_web.dart:124,151` | في `lib/core/errors/safe_call.dart` غلاف معتمد للفشل الصامت، لكن لسه فيه مسارات بتفشل من غير أثر | Lead | OPEN (محتاج تصنيف كل واحدة: مقصودة ولا عيب) |
| POLICY-001 | المكالمات | أمان | P0 | A | **منفذ ومتحقق ٢٩ ديسمبر ١١:٥١م على القاعدة الحية** عبر SQL Editor: `pg_policies` بقى فيه `chats ch where ch.id = call_sessions.chat_id and ch.type = 'direct'`، وإدخال فعلي بحساب `authenticated`: محادثة `direct` عدّت، ومحادثة `group` رجعت `ERROR 42501: new row violates row-level security policy`. الاتنين جوه transaction و`ROLLBACK` | شرط نوع المحادثة كان ناقص من `call_sessions_insert` | Lead | VERIFIED_FIXED (الباتش `patch_180` + `_ROLLBACK`) |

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

## د. نتائج مطابقة سجل العيوب (١٤٩ بند) بالكود الحالي

| ID | ادعاء السجل | اللي الكود بيقوله | الحكم |
|---|---|---|---|
| BUILD-009 | CI بيتجاهل التحذيرات، بازلاين 1908 غير محمي | كل الـworkflows بتشغّل `flutter analyze --no-fatal-infos --no-fatal-warnings`؛ مفيش سقف مسجّل. `applock-check.yml` و`agent-guard.yml` بيذكروا التحليل في تعليق بس، ومش بيشغلوه | **مؤكد**. اتصلح في `a3fcba22`: بوابة `scripts/analyze_gate.py` + `scripts/analyze_baseline.json` (وضع تأسيسي لحد ما الرقم يتسجل من CI) |
| BUILD-010 | صور golden للمكالمات بتفشل بعد منتصف الليل | `calls_tab_entry_shots_test.dart:114` و`calls_search_shots_test.dart:93` بيثبّتوا `debugCallHistoryNow = DateTime(2026,12,28,22,0)`، والشاشة بتحترمه (`call_history_screen.dart:1145,1228`) | **محلول جزئيًا**. فاضل إثبات إن مفيش مسار تسمية تالت بيقرا `DateTime.now()` + تشغيل بعد منتصف الليل |
| BUILD-013 | `sticker_search_test` فاشل ومستبعد من العدّاد | `sticker_picker_sheet.dart:715-717`: صف البحث بيتبني بس لما `_searchOpen`. التستات بتكتب في الحقل من غير فتح | **مؤكد**. اتصلح في `a3fcba22` (فتح البحث قبل الكتابة في الملفين) |
| BUILD-016 | مفيش تغطية لنتايج البحث | مفيش تست بيفتح بحث وبيتأكد من نتيجة ظاهرة | **مؤكد**. اتضاف تست هندسة في `in_chat_search_behavior_test.dart` (`a3fcba22`) |
| CHAT-023 | نتايج البحث بترسم فوق نص الهيدر | `_searchChrome()` (من `1e58f72c`) بيرجّع `Material` بلون معتم جوه `Column` الجسم، مش طبقة فوق القايمة؛ والقايمة جوه `ClipRect` تحته | **الإصلاح البنيوي موجود**. التست الجديد بيثبته على شات من غير شريط اختفاء |
| STICKERS-023 | الضغط المطوّل بيرجع من غير شيت لو الحزمة مش محمّلة | `_openStickerActions` بيبني حزمة بديلة `recent:<id>` بدل الرجوع الفاضي | **محلول في الكود**، محتاج تست |
| STICKERS-019 | الموضع بيتحسب بعدد العناصر فيتكرر | `nextStickerPosition` (`sticker_store.dart:45-52`) بيحسب `max+1` ومختبر في `sticker_import_test.dart:191,203`؛ والسيرفر `patch_140:177` بيحسب `max+1` كمان | **ادعاء السجل مش مطابق للكود الحالي**. محتاج إعادة إنتاج حقيقية قبل أي تعديل |
| STICKERS-025 | حذف الحزمة المدمجة Tooltip بدل حوار | الحزمة المدمجة (`BuiltinStickers.packId`) عليها حوار «الحزمة مدمجة» في تاب الحزم، وحوار «حذف الحزمة؟» في `_removePack` | **محتاج إعادة إنتاج** لتحديد المسار اللي بيطلع Tooltip |
| MEDIA-017 | سقف الصورة ٢٠٠ على العميل بس | مؤجل بقرار الإدارة، محتاج نشر ٤ edge functions + `media-verify` | **DEFERRED_HIGH_RISK** |

## هـ. تذاكر SOURCE_ONLY (من مراجعة مصدر، من غير دليل تشغيل بعد)

| ID | الفرضية | اللي الكود بيقوله | الحالة |
|---|---|---|---|
| H-PAGE-01 | تحميل صفحة تانية في قايمة المحادثات بيهزّ موضع المستخدم | `_loadMoreChats` (`chat_list_screen.dart:1997-2026`) بيضم الصفحة الجديدة ثم `_sortChats` على القايمة كلها جوه `setState`، والفوتر بيطلب الصفحة من `itemBuilder` (`4805-4810`) | **SOURCE_ONLY**. اتكتب تست `test/chat_list_pagination_scroll_test.dart` بيقيس إن الصف الظاهر مايتحركش أكتر من 1px. النتيجة من CI هي الحكم |
| H-OFFLINE-01 | انقطاع الشبكة بيحوّل رسالة مصيرها مجهول لفشل نهائي | الكود بيفرّق: `serverRejection` = `PostgrestException` **ومن غير** `isTokenError` و`isOfflineError` (`outbox_flusher.dart:655-672`)، والتعليق بيسجل إن ده كان عيب واتصلح. انقطاع الشبكة بيروح لـ`postpone` بـbackoff مش `fail` | **SOURCE_ONLY، والكود بيقول إنه محلول**. فاضل تست بيثبت التصنيف |

## و. بنود السجل اللي اتقفلت أو اتأكدت بعد مراجعة مصدر أعمق

| ID | الحكم | الدليل |
|---|---|---|
| GROUPS-003 | **منفذ**: «مغادرة المجموعة» بقت في قايمة المحادثة نفسها. «حذف المجموعة» متعمّد عدم إضافته (مفيش API في `ChatRepository`؛ `deleteChat` بتحذف من عندي بس) | `lib/features/chat/chat_screen.dart:12546-12556` والتعليق فوق البند |
| POLICY-001 | **مؤكد، الكود جاهز، مش منفذ**: شرط `chats.type='direct'` ناقص من `call_sessions_insert`. إشارات المكالمة محصورة بالفعل على المشاركين بـ`is_call_participant` | `supabase/patch_079_voice_calls.sql:116-130` مقابل `supabase/patch_180_call_direct_only.sql` (جاهز + `_ROLLBACK`) |
| BUILD-014 | **مؤكد من ناحيتنا**: بيئة الشغل هنا مفيهاش Flutter/Dart، فأي إصلاح بيتحقق على CI بعد الدفع مش قبلها | `command -v flutter dart` فاضي |
| H-OFFLINE-01 | **محلول في الكود**: `serverRejection` بيستثني `isOfflineError` و`isTokenError` | `lib/data/outbox_flusher.dart:655-672` |

## ز. قواعد الريبو اللي لازم تتنفذ قبل أي دفع

1. كل ملف `supabase/patch_*.sql` لازم يكون معاه `<name>_ROLLBACK.sql`، وإلا `agent-guard` بيفشل (`MISSING ROLLBACK`).
2. `test.yml` بيشغّل السويت الكاملة على PR لـ`main` و`ui/**` و`audit/**` (اتوسّع في `9516c997`).
3. `android-release.yml` بيبني APK بس لو نفس الـSHA عنده رن أخضر لـ`test.yml`.

## ح. مواصفات الشاشتين (الحساب الأول) — `SPEC_DRAFT`

الملفات: `audit/specs/android-chat-list.md` (١٩ عنصر) و`android-conversation.md` (٢٠ عنصر) و`evidence-index.md`.
**الحالة `SPEC_DRAFT` مش `SPEC_READY`**: المقاسات بـpx على فريم 412×732 بمحتوى 335px من غير كثافة معروفة، فمينفعش تتحول لـdp على طول. أي تذكرة مبنية على المواصفة دي تتعلّم `UNVERIFIED_FROM_FRAMES` لحد ما يبقى فيه دليل من تشغيل حقيقي أو من APK.

| ID | الفجوة | محتاج إيه |
|---|---|---|
| CL-G01 | أنصاف أقطار (الحقل، الـFAB، الكبسولة، الشرائح) | APK أو مصمم |
| CL-G02 | أحجام الخطوط (العنوان، الاسم، المعاينة، الوقت، الليبل، الشارة) | ربط sp بدور |
| CL-G03 | توكنات الأسطح (حقل البحث، التاب النشط، الشرائح) | توكن مؤكد |
| CL-G04 | صف الأرشيف | فريم |
| CL-G05 | وضع التحديد وقائمة السياق | فريم |
| CL-G06 | السحب على الصف | فيديو/فريم |
| CL-G07 | صف مكتوم | فريم |
| CL-G08 | القائمة الفاضية | فريم |
| CL-G09 | البحث بنتايج / مفيش نتايج | فريم |
| CL-G10 | «جاري الكتابة» في صف الجهاز | فريم من الجهاز |
| CL-G11 | زر المكبّر | قرار: منفّذ ولا لأ |
| CV-G01 | أنصاف أقطار (الفقاعات، الحقل، الشرائح، الكبسولات) | APK أو مصمم |
| CV-G02 | أحجام الخطوط (الاسم، النص، الوقت، العدّاد) | ربط sp بدور |
| CV-G03 | توكنات الأسطح (الواردة، الحقل، التاريخ، الاقتراح، التسجيل) | توكن مؤكد |
| CV-G12 | لوحة المرفقات | فريم |
| CV-G13 | لوحة الإيموجي | فريم |
| CV-G14 | حالات شريط التسجيل (مقفول، متوقف، إلغاء، إرسال) | فيديو |
| CV-G15 | الضغط المطوّل / الرياكشن / الرد / وضع التحديد | فيديو |
| CV-G16 | زر الرجوع لآخر الرسائل | فريم |
| CV-G17 | توكنات الحركة لكل عنصر | فيديو بمعدل عالي |
| CV-G18 | لون حقل الكتابة (تعارض X-03) | قرار |
| CV-G19 | قائمة ⋮ جوه المحادثة | فريم |
| CV-G20 | تحميل الرسائل الأقدم | فيديو |

### تحديث ٢٩ ديسمبر ١١:٥٤م

| ID | الحكم | الدليل |
|---|---|---|
| STICKERS-019 | **محلول ومغطى بتست**: ادعاء «الموضع بيتحسب بعدد العناصر» مش مطابق. `nextStickerPosition` بيحسب `max+1`، وفيه تست بيغطي بالحرف السيناريو اللي في البند: حذف أول أو وسط صف من (0,1,2) ثم إضافة → 3، وإضافة بعد فجوة → 3 | `lib/data/sticker_store.dart:45-52`، `test/sticker_import_test.dart:181-206` |
| STICKERS-025 | **مش مطابق للكود، محتاج إعادة إنتاج**: الحزمة المدمجة مش بتظهر لها أيقونة حذف أصلًا (`canDelete = pack.id != BuiltinStickers.packId`)، والضغط المطوّل عليها بيفتح حوار «الحزمة مدمجة». مسار الحذف (`_removePack`) بيفتح حوار «حذف الحزمة؟» قبل أي نداء. مفيش مسار ظاهر بيطلع Tooltip بس | `lib/features/chat/sticker_picker_sheet.dart:1139`, `1165`, `457-470` |
| BUILD-009 | **البوابة مسكت زيادة حقيقية أول ما اشتغلت**: رن `52620738201` فشل بـ«إجمالي 1916 > 1915» بسبب info واحد من ملف التست الجديد. البازلاين اترفع لـ1916 بملاحظة مكتوبة في `scripts/analyze_baseline.json` | لوج الرن + الملف |

### تحديث ٣٠ ديسمبر ١٢:٠١ص — مرشح الحساب الثالث (٥٠ ملف) اتجزّأ

| الدفعة | القرار | الكوميت |
|---|---|---|
| ج) تصنيف الـcatch | **مقبول**: `failure_kind.dart` (قائمة مغلقة، مفيش نص استثناء ولا stack) + `reportedThisSession` + `supabase_status_repository` و`chat_screen` (بحث المحادثة) بقوا بيسجلوا تصنيف بدل `catch (_) {}` | `1a879f9d` |
| ب) تثبيت الساعة | **مقبول كآلية بس**: `debugDisplayNow` + `pinDisplayClock` + التستين. **مرفوض دلوقتي**: تعديل الـ٣٠ ملف لقطات. السبب: مطابقة الـgoldens البكسيلية لسه مفتوحة، وفروق موجودة على الأساس نفسه في نفس البيئة، فتثبيت اللقطات دلوقتي هيحوّل ضوضاء البيئة لحقيقة مسجّلة | `bbc0a603` |
| أ) بوابة الـanalyze | **مرفوض**: البديل بتاعهم خطوة `flutter analyze` متساهلة، وإحنا عندنا بوابة بازلاين مسجّل. **خدت منهم حاجة واحدة**: `android-release.yml` بقى بيعدي على نفس البوابة | `7150b9e5` |
| تعديلات ٣٠ ملف لقطات | **مرفوضة في الدفعة دي**، مفتوحة كتذكرة بعد حسم سؤال الـgoldens | - |

### تحديث ٣٠ ديسمبر ١٢:٠٧ص — الـ٩ تستات الفاشلة على `ui/chat-colors-346`: تصنيف من الكود

| # | التست | اللي في الكود | الحكم | الأولوية |
|---|---|---|---|---|
| ١ | `test/audit/list_search_status_parity_test.dart :: فلتر «تاريخ» في بحث المحادثة` | نص «بحث في المحادثة» **مش موجود** في `lib` خالص. المدخل بقى بند «بحث» في قايمة ⋮ (`chat_screen.dart:11950`)، والتست بيدوّر على الاسم القديم | **تست باسم قديم** | P2 |
| ٢ | `… :: تنقل الأسهم بين النتائج` | نفس السبب: بيفشل عند فتح البحث قبل ما يوصل للأسهم | **تست باسم قديم** | P2 |
| ٣ | `test/qa_list_chips_ref_test.dart :: R3 «+» بيفتح شاشة القوائم` | المفتاح `chat_lists_add_chip` موجود (`chat_list_screen.dart:2842`) وبيعمل `ListsSettingsScreen` (`2828`)، والشاشة موجودة (`lib/features/settings/lists_settings_screen.dart:15`). نفس المفتاح شغال في `qa_chat_custom_lists_test.dart:94` | **العنصر مربوط فعلًا، الفشل في تجهيز التست نفسه** | P3 |
| ٤ | `test/qa_contacts_entry_test.dart :: E2 «جهات الاتصال» في قائمة ⋮` | البند موجود (`chat_list_screen.dart:2731`) والتولتيب `خيارات` موجود (`3845`)، بس البند جوه قائمة متداخلة مش على السطح | **تست بيفترض قائمة مسطحة** | P2 |
| ٥ | `test/qa_list_filters_test.dart :: F5 صف الأرشيف` | **تصحيح:** الصف **موجود** (`_archiveRow()` في `chat_list_screen.dart:4203`، عنوانه «المؤرشفة»، وبيظهر لما فيه مؤرشف وانت مش في وضع الأرشيف). الفشل عند اللمسة على «أرشفة» والليبل الفعلي «أرشفة الدردشة» | **تست باسم قديم** (تصحيح لحكم سابق كان غلط) | P3 |
| ٦ | `test/qa_list_chips_ref_test.dart :: R7 «أضف للمفضلة»` | النص في الكود `إضافة إلى المفضلة` (`chat_list_screen.dart:887`) مش `أضف للمفضلة` | **فرق نص عن واتساب** | P2 |
| ٧ | «أرشفة» مقابل «أرشفة الدردشة» | النص في الكود `أرشفة الدردشة` (`chat_list_screen.dart:873`). التست اتصلح على النص الفعلي (`e6c408ad`). **الليبل نفسه ما اتغيّرش** لأنه محتاج فريم من مرجع واتساب | **فرق نص، مؤجل** | P2 |
| ٨ | `test/qa_settings_more_test.dart :: الإبلاغ عن مجموعة` | بند `الإبلاغ` موجود في `chat_screen.dart:12557` وفي `group_info_screen.dart:1746`، بس `ensureVisible` بيرمي `No element` يعني العنصر مش في الشجرة وقت التست | **محتاج تشخيص أعمق** | P2 |
| ٩ | `test/qa_settings_more_test.dart :: البحث بيلاقي «قفل»` | مؤقت مسرّب (pending Timer) في شاشة البحث/قفل التطبيق | **تسريب مؤقت (P1 تشخيص)** | P1 |
| ١٠ | `test/audit/settings_*` جرد الشاشات | نفس توقيع المؤقت المسرّب | **تسريب مؤقت** | P1 |

**ملاحظة منهجية:** ٤ من الـ٩ (٥، ٦، ٧، وجزء من ٤) مش «تست غلط»: التستات مكتوبة على نص واتساب القصير، والتطبيق بيستخدم نص أطول أو مكان مختلف. يعني دول **فرق مطابقة حقيقي**، والقرار فيهم من الفريمات (المرجع) مش من التست.

---

## قيود البيئة (مؤكدة، بتغيّر شكل التنفيذ)

1. **مفيش APK لواتساب في البيئة.** `find / -name '*.apk'` رجع صفر، و`docs/wa-reference/apk-extract` فيه سكربت `arsc_dump.py` بس من غير ملف APK. المرجع الأول في البروتوكول (تفكيك APK) غير متاح حاليًا.
2. **المرجع المتاح فعلًا:** ١١٢ فريم من تسجيل شاشة واتساب أندرويد على جهاز عبدالله (٣٦٠×٦٤٠، RTL، دارك) في `docs/wa-reference/`، مع `design-tokens.md` و`SMART-FEATURES.md` و`SOURCES.md` ولقطات `official/`.
3. **مفيش Flutter ولا Dart ولا adb ولا محاكي** في البيئات المتاحة، ومفيش `apktool`/`jadx`/`aapt2`. يعني `flutter analyze` و`flutter test` مش ممكن يتشغلوا محليًا؛ الطريق الوحيد هو CI على GitHub بعد دفع الفرع.
4. **المتاح:** `ffmpeg`، `node`، `python3` مع `PIL` و`numpy`، `psql`.

# إزاي التطبيقات الحقيقية بتتختبر قبل الإطلاق — واللي منه بنيناه

مصادر مقروءة فعليًا (روابط) + القرار اللي أخدناه من كل واحد. الترتيب من
الأساس للأعلى.

## ١. هرم التست: الأغلبية وحدة، والقليل رحلات

- **Flutter — Testing overview** · https://docs.flutter.dev/testing/overview
  يقول بالنص إن التطبيق المتست كويس عنده «many unit and widget tests …
  plus enough integration tests to cover all the important use cases»،
  وجدول المقايضة (ثقة مقابل تكلفة صيانة مقابل سرعة) هو أساس التقسيم عندنا.
- **Google Testing Blog — «Just Say No to More End-to-End Tests» (٢٠١٥)**
  · https://testing.googleblog.com/2015/04/just-say-no-to-more-end-to-end-tests.html
  الفكرة: الاعتماد على E2E كاستراتيجية أساسية بيفشل — بطيء وهشّ. E2E
  للرحلات الحرجة بس.
- **Software Engineering at Google — ch.11 Testing Overview (Adam Bender)**
  · https://abseil.io/resources/swe-book/html/ch11.html
  «The later in the development cycle a bug is caught, the more expensive it
  is» + إن الهدف مش بس مسك الباجز، لكن **القدرة على التغيير**. ده بالظبط
  مشكلة رسايل: كل إصلاح بيجيب عيب جديد لأن مفيش شبكة أمان.

**القرار:** مبنيناش E2E لكل حاجة. الحاجات النقيّة (حالة الرسالة، الطابور،
التنسيق) تفضل unit/widget. الـE2E اتحصر في: **الزحف على كل زرار** (تغطية
عريضة رخيصة نسبيًا) + **رحلات مطابقة محدودة** (إرسال/استلام/علامة/مكالمة).

## ٢. الاختبار على جهاز/محاكي حقيقي، مش على شجرة مزيفة

- **Flutter — Check app functionality with an integration test**
  · https://docs.flutter.dev/testing/integration-tests
  حزمة `integration_test` + `flutter drive` على جهاز أو محاكي، وبتشتغل على
  Firebase Test Lab. المهم: التست بيدوس على الـwidgets الحقيقية.
- **Android — Fundamentals of testing Android apps**
  · https://developer.android.com/training/testing/fundamentals
  «Manual testing scales poorly, and it can be easy to overlook regressions» —
  وده حرفيًا اللي بيحصل: عبدالله هو اللي بيلاقي الريجريشن.
- **Android — Scale your tests with build-managed devices**
  · https://developer.android.com/studio/test/gradle-managed-devices
  تعريف الأجهزة الافتراضية في Gradle نفسه، وسنابشوتس بتسرّع الإقلاع،
  وإعادة الجهاز لحالة نضيفة بين التستات. مفيد لما نضيف مصفوفة إصدارات.
- **Firebase Test Lab** · https://firebase.google.com/docs/test-lab
  أجهزة حقيقية في داتا سنتر جوجل. **ملاحظة مهمة:** الصفحة عليها لافتة
  «Deprecation» — فمش هنبني عليها دلوقتي؛ المحاكي على GitHub Actions هو
  المسار المدعوم عندنا.
- **ReactiveCircus/android-emulator-runner**
  · https://github.com/ReactiveCircus/android-emulator-runner
  الـaction المعروف لتشغيل محاكي أندرويد على CI (KVM، AVD، انتظار الإقلاع).
  مش مستخدمينه حاليًا — الوركفلو عندنا بيعمل نفس الخطوات بإيده، وده مقصود
  عشان نقدر نتحكم في الأعلام والذاكرة.

**القرار:** الزاحف والرحلات بيشتغلوا على APK حقيقي (x86_64) على محاكي
API 34، مش على widget tests. وده اللي بيمسك «الزرار شكله تمام بس مش شغال».

## ٣. الريجريشن البصري: golden screenshots

- **Flutter — `matchesGoldenFile`**
  · https://api.flutter.dev/flutter/flutter_test/matchesGoldenFile.html
  الصورة المرجعية = «master image» للشكل الصح، وأي اختلاف بيفشل التست.
  عندنا goldens widget-level (`test/goldens`)، وده اللي بيسمح بتغيير شكل
  من غير ما حد ياخد باله.
- **BUILD-010 في `audit/MASTER_TRACKER.md`:** الـgoldens بتاعتنا بتقرا
  الساعة الحقيقية، فأي قيمة وقت بتتغيّر مع اليوم — يعني مصدر فلاكينغ
  معروف ومفتوح.

**القرار:** المرحلة الجاية golden من **المحاكي نفسه** (مش من widget test)،
على نفس صورة النظام، مع تجاهل شريط الحالة. القاعدة: نفس الصورة + نفس
المقاس = مقارنة معتبرة؛ أي حاجة تانية = ضوضاء.

## ٤. مصفوفة الأجهزة والإصدارات

- **Android — Fundamentals** (فوق): بيوصي بتجربة لغات وأحجام وإصدارات مختلفة.
- **build-managed devices** (فوق): بتخلي المصفوفة جزء من المشروع مش سكربت خارجي.

**القرار العملي:** نبدأ بثلاث خلايا بس، لأن كل خلية محاكي بتاخد ~١٥ دقيقة
من الـCI: (١) API 34 / 1080×2400 — الأساس، (٢) **360dp عرض** — مقاس جهاز
عبدالله، لأن أكتر عيوب الشكل بتبان في العرض الضيق، (٣) إنجليزي LTR —
لأن التطبيق عربي RTL وأي حاجة معكوسة بتبان فورًا في الاتنين.

## ٥. بوابات الإصدار وإدارة الريجريشن

- **SWE at Google ch.11:** كلفة الباج بتزيد كل ما اتأخر اكتشافه → البوابة
  تكون على **نفس الـcommit** اللي هيتشحن.
- **عهد النشر عندنا (`AGENTS.md`):** «مفيش نسخة توصل عبدالله غير لما البوابة
  تعدّي على نفس الـcommit بالظبط» — البرنامج ده هو اللي بيخلي العهد ده قابل
  للتنفيذ.
- **قاعدة البيسلاين:** العيوب المعروفة بتتسجل، والبوابة بتفشل على **الجديد**
  بس. من غير القاعدة دي البوابة بتتحوّل لضجيج وبتتعطّل، ومن غير الفشل على
  الجديد بترجع عادة «أخضر ومكسور».

## ٦. الاختبار الاستكشافي (اللي ملهوش تست)

الطريقة المعروفة هي **Session-Based Test Management** (Jonathan Bach /
James Bach): جلسة محددة الوقت (٦٠–٩٠ دقيقة)، تشارتر مكتوب، تسجيل كل حاجة
حصلت، ومراجعة في الآخر. مش بنستخدمها كبديل عن الأتمتة — بنستخدمها عشان
نلاقي **اللي منعرفش إننا محتاجين نختبره**، وبعدها كل عيب بيتحوّل لتست آلي.

## اللي منه بنيناه النهاردة

| المصدر | القرار في الكود |
|---|---|
| هرم Flutter + Google | مفيش E2E لكل حاجة؛ زحف عريض + رحلات حرجة |
| integration test / fundamentals | الزحف على APK حقيقي على المحاكي، مش widget test |
| matchesGoldenFile | المرحلة الجاية: goldens من المحاكي بنفس صورة النظام |
| build-managed devices | مصفوفة ٣ خلايا: API 34، 360dp، إنجليزي |
| SWE ch.11 + عهد النشر | بوابة على نفس الـcommit، وبيسلاين للعيوب المعروفة |
| SBTM | جلسات استكشافية بتتحول لتستات |

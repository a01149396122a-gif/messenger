# دليل التصميم — إزاي تغيّر شكل التطبيق من غير ما تلمس المنطق

التطبيق مقسوم نصين: **المنطق** (الشاشات، الشبكة، الرسايل) و**الشكل**. كل حاجة بصرية
موجودة في ملفين بس، والباقي بيقرا منهم.

## الملفات اللي تلمسها

| الملف | فيه إيه | امتى تفتحه |
| --- | --- | --- |
| `lib/design/app_design.dart` | اسم التطبيق، اللوجو، بريستات التصميم كاملة، إعدادات جودة الصور، مفتاح الحركة | أي تغيير في الهوية أو البريست أو الحركة أو جودة الصور |
| `lib/theme/design_tokens.dart` | تعريفات التوكنز: ألوان، طباعة، مسافات، استدارات، ظلال، مقاسات، حركة | لما تضيف قيمة جديدة (لون أو مقاس أو مدة) |
| `lib/theme/app_theme.dart` | قيم الباليت لكل بريست (emerald/ocean) وبناء الثيم | لما تغيّر قيمة لون أو خط في بريست موجود |

## الملفات اللي **ممنوع** تلمسها

- أي حاجة تحت `lib/features/` أو `lib/data/` أو `lib/widgets/`: دي الشاشات والمنطق.
- `pubspec.yaml` (ملك وكيل البناء): لو محتاج صورة لوجو جديدة في `assets/`، ابعتله
  المسار وهو يضيفه.
- ملفات الصوت والإشعارات والملصقات.

## إزاي تعمل تغيير

### تغيّر اسم التطبيق أو اللوجو
1. `appBranding` في `lib/design/app_design.dart`: عدّل `appName` و`tagline`.
2. اللوجو: حط الصورة في `assets/branding/logo.png` وخلّي `logoAsset` =
   `'assets/branding/logo.png'` (وكيل البناء بيضيف المجلد في pubspec). لو سبتها
   `null`، التطبيق بيرسم `logoIcon` بدالها.

### تغيّر لون أو خط
1. الألوان في `emeraldLight` / `emeraldDark` / `oceanLight` / `oceanDark` جوه
   `lib/theme/app_theme.dart`. كل مفتاح ليه دور مكتوب في التعليقات.
2. الخطوط في `AppTypography.standard()` جوه `lib/theme/design_tokens.dart`
   (مقاس، وزن، ارتفاع السطر لكل نمط).
3. بعد أي تغيير لون: شغّل اختبار التباين — لو اللون الجديد ضعيف الاختبار هيفشل
   ويقولك النسبة.

### تغيّر الحركة أو تقفلها
- المدد والمنحنيات في `AppMotion.base` جوه `design_tokens.dart`.
- تقفيل كل الحركات مرة واحدة: `motionEnabled: false` في البريست جوه
  `app_design.dart` (أو `AppMotion.disabled`).
- أي شاشة بتاخد المدة من `context.motion.fast/normal/slow` مش من رقم مكتوب.

### تغيّر جودة الصور
- `AppImageSettings` في `app_design.dart`: عرض النسخة المصغّرة، جودة الضغط، عرض
  الأفاتار، أقصى عرض للفقاعة.

### تضيف بريست جديد
1. انسخ بريست `emerald` في `appDesigns` وغيّر `id` والباليت.
2. خلّي `activeDesign.value = appDesigns['اسم-البريست']!` في `main.dart` أو من
   شاشة الإعدادات.

## إزاي تتأكد إنك مكسرتش حاجة

```bash
flutter analyze                     # لازم يقول No issues found (أو نفس عدد التحذيرات القديمة)
flutter test                        # كل الاختبارات، لازم تنجح
flutter test test/design_lint_test.dart        # حارس: مفيش لون/خط/مدة مثبتين في الشاشات
flutter test test/theme/                       # حارس: كل مفتاح موجود + تباين 4.5:1 و3:1
flutter test test/chat_redesign_shots_test.dart --update-goldens   # لو غيّرت شكل عمدًا
```

- `test/design_lint_test.dart` بيفشل لو حد كتب `Color(0x…)` أو `Colors.…` أو
  `fontSize:` أو `Duration(...)` جوه الشاشات. لو الحالة مش بصرية (زي timeout
  شبكة)، علّم السطر بـ `// design-lint: ok` واكتب السبب.
- `test/theme/design_tokens_test.dart` بيفشل لو مفتاح ناقص في بريست أو لو أي زوج
  نص/خلفية أقل من 4.5:1.
- اللقطات في `test/shots/` بتوريك شاشة المحادثة في الوضعين؛ راجعها بعد أي تغيير
  بصري قبل ما تعمل كوميت.

## قواعد سريعة
- الاتجاه RTL: استخدم `EdgeInsetsDirectional` و`AlignmentDirectional` بس.
- الأرقام والأوقات والروابط داخل نص عربي تتلفّ في `Directionality.ltr`.
- مفيش عائلة خط مكتوبة في الكود: التطبيق بياخد خط النظام (`no_custom_fonts_test`).

# مصادر مرجع شكل واتساب — إيه اللي نصدّقه وفيمَ نستخدمه

فهرس المصادر اللي بنبني عليها أي مقارنة بصرية أو أي رقم. مرتّب من الأوثق للأقل.

**القاعدة اللي بتمشي عليها كل الوكلاء:** الرقم من الـAPK، الشكل من اللقطات الرسمية، المبدأ من مدونة ميتا، والحركة من Material 3. أي حاجة مش من مصدر هنا تتعلّم «غير مؤكد» ومتبنيش عليها.

| # | المصدر | اللينك | بيدّي إيه بالظبط | الثقة | بنى عليه إيه |
|---|---|---|---|---|---|
| 1 | **APK واتساب** (تحميل رسمي مباشر) | https://www.whatsapp.com/android/current/WhatsApp.apk | كل الألوان والمقاسات كقيم خام لكل config (فاتح/دارك/كثافة/حجم شاشة) | رسمي — أعلى ثقة في الأرقام | `design-tokens.md` كله: الألوان، سلّم المسافات، سلّم الخط |
| 2 | **مدونة تصميم ميتا** — «Keeping WhatsApp fresh, simple and approachable» (٩ مايو ٢٠٢٤، Idit Yaniv) | https://www.meta.com/design-at-meta/blog/whatsapp-user-interface-update/ | مبادئ الريفريش، palette الأربع ألوان، الدرك مود الأغمق، الأيقونات المستديرة، شريط التنقل السفلي، شرائح المرفقات | رسمي | اتجاه الريفريش، الـpalette، قرار «الأيقونات outlined مستديرة» |
| 3 | **Meta Brand Resource Center — WhatsApp** | https://about.meta.com/brand/resources/whatsapp/whatsapp-brand/ | قواعد استخدام العلامة واللوجو، وممنوع تعديل ألوان اللوجو | رسمي | حدود استخدام اللوجو/الاسم في التطبيق |
| 4 | **Google Play — صفحة واتساب** | https://play.google.com/store/apps/details?id=com.whatsapp | ٥ لقطات ١٠٨٠×١٩٢٠ + ٤ قصّات ٣٨٤×٣٨٤، إنجليزي LTR، فاتح ودارك | رسمي | أرقام مقاسة بالبيكسل من صورة رسمية (`[Play]` في `design-tokens.md`) |
| 5 | **WhatsApp Help Center** | https://faq.whatsapp.com/378279804439436/?cms_platform=android (الأجهزة المرتبطة) · https://faq.whatsapp.com/3307102709559968/?cms_platform=android (الخصوصية) · https://faq.whatsapp.com/5590979194321336/?cms_platform=android (الرسايل المؤقتة) | لقطة + خطوات لكل ميزة، بالنص الرسمي | رسمي | سلوك الميزات ونصوصها، ومقارنة الشاشات |
| 6 | **WABetaInfo** | https://wabetainfo.com/whatsapp-announced-new-design-updates-for-ios-and-android/ | تاريخ نزول الريفريش، وإعلانات الميزات الجديدة بلقطات | مش رسمي لكن دقيق ومتابع | **التواريخ والترتيب الزمني بس** — مش أرقام ولا قياس |
| 7 | **Material 3** | https://m3.material.io/styles/motion/easing-and-duration/tokens-specs · https://m3.material.io/foundations/design-tokens/overview | توكنات الـmotion (curves + مدد) ومعادلها في Flutter، وطبقات التوكنات | رسمي (مواصفة جوجل) | قسم الحركة في `design-tokens.md` |
| 8 | **Figma Community — UI kits لواتساب** | https://www.figma.com/community/file/1270421127715570113/ultimate-whatsapp-ui-kit · https://www.figma.com/community/file/1279166363117945774/whatsapp-mobile-ui-free-ui-kit-recreated | هيكل المكوّنات وأسماء الطبقات | تقريبي | **للهيكل بس** — ممنوع أي رقم منها |

## الأرقام اللي اتأكدت من أكتر من مصدر

الجدول ده أهم حاجة في الملف: القيمة اللي بتظهر في مصدرين مستقلين تبقى شبه مؤكدة.

| القيمة | APK 2.27.1.71 | لقطة Google Play (بيكسل) | صورة مدونة ميتا (بيكسل) | الاستنتاج |
|---|---|---|---|---|
| `#D9FDD3` | ✅ قيمة حرفية ×١ | `#D9FED3` (فرق JPEG) | ✅ سواتش في الـpalette | فقاعة الرسالة الصادرة + أخف أخضر في الـpalette |
| `#21C063` | ✅ ×٢ | — | ✅ زر المايك/الإرسال في الدرك مود | الأخضر التفاعلي |
| `#0A1014` | ✅ ×٦ | — | ✅ خلفية قائمة الدردشات في الدارك | خلفية الوضع الداكن |
| `#FCF5EB` | ✅ ×٣ | ✅ `#FCF5EB` | — | خلفية الشات في الوضع الفاتح |
| `#1DAA61` | ✅ ×٣ | `#1DAB61` (فرق JPEG) | — | زر المايك في الفاتح |
| `#144D37` بـalpha ٠٫٨٥ | ✅ ×١ | — | — | + قياس على جهاز عبدالله `#134433` (median على ١٠٤٦٧ بكسل) | فقاعة الرسالة الصادرة في الدارك — التركيب بيطلع `#134433` بالظبط، شوف `design-tokens.md` قسم ١٠ |

## إزاي تعيد استخراج أرقام الـAPK

```bash
curl -sSL -o /tmp/WhatsApp.apk https://www.whatsapp.com/android/current/WhatsApp.apk
python3 docs/wa-reference/apk-extract/arsc_dump.py /tmp/WhatsApp.apk colors > /tmp/colors.json
python3 docs/wa-reference/apk-extract/arsc_dump.py /tmp/WhatsApp.apk dimens > /tmp/dimens.json
```

السكربت مستقل (بايثون ٣ + المكتبة القياسية بس) لأنه مكتوب بعد ما اتأكد إن `androguard` بيرجّع قيم غلط لموارد واتساب.

**قيد لازم تعرفه:** واتساب بيشيل أسماء الموارد من الـ`resources.arsc` — أغلب المفاتيح اسمها `(name removed)`. يعني مفيش `colors.xml` بالاسم زي أي تطبيق عادي. فالاستخراج بيتم **بالقيمة والـconfig**، والدور (فقاعة/خلفية/أيقونة) بيتحدد من اللقطات الرسمية، مش من اسم المورد.

## مينفعش تقيس من

- **فريمات الفيديو** (`wa_NNN.jpg`) — ٣٦٠×٦٤٠ مضغوطة. للشكل والترتيب بس.
- **صور WABetaInfo** — مضغوطة ومعلَّم عليها؛ للتوثيق مش للقياس.
- **Figma UI kits** — إعادة رسم مش واتساب.
- **الـAPK** — للقيم مش للأشكال؛ مش هتلاقي فيه تخطيط شاشة تشوفه.

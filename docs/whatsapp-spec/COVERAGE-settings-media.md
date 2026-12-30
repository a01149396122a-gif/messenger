# تغطية مواصفة واتساب: الإعدادات والوسائط

مراجعة `docs/whatsapp-spec/` (APK واتساب 2.26.49.1، موثّق في `PROVENANCE.md`)
مقابل شاشات الإعدادات ومسار الوسائط في التطبيق.

## الخلاصة

**الفولدر مالوش أي قيمة مقاسة للإعدادات ولا للوسائط.** اللي فيه أربع مكوّنات
بس: شريط الكتابة، الفقاعة، صف قائمة المحادثات، لوحة الملصقات — بالإضافة
للحركة والألوان غير المربوطة بمكوّن (`unverified.txt` §7).

يعني «طابق الإعدادات والوسائط على الأرقام دي» مالوش مقابل رقمي في الفولدر
لأي من الاتنين. اللي اتعمل هنا: التحقق من الأرقام المقاسة اللي **موجودة
فعلًا** في الريبو (`docs/wa-reference/design-tokens.md` §7) على الإعدادات،
وتصحيح ربط `WASPEC-001` بعد فك `layouts.json` (§٤)، وتسمية اللي محتاج
قياس جديد (§٥).

**مفيش تعديل كود في الفولدر ده**: مفيش رقم مقاس بيخالف الكود، والتعديل
الوحيد اللي كان مطروح (أفاتار ٥٦) طلع مبني على ربط غلط ومكانش هيتصلح.

## ١. الإعدادات: مقاسة من مصدر تاني، ومطبَّقة

الأرقام مش من `whatsapp-spec`، هي من `docs/wa-reference/design-tokens.md` §7
وثابتة كـregression في `test/settings_apk_metrics_test.dart`:

| الخاصية | واتساب | عندنا | الحالة |
|---|---|---|---|
| عنوان الصف | 16sp (ستايل `0x7f150401`) | `SettingsType.rowTitleSize` = 16، `settings_widgets.dart:562` | مطابق |
| شرح الصف | 14sp + `lineSpacingExtra` 3dp (ستايل `0x7f150400`) | `rowSubtitleSize` 14 + `rowSubtitleLineSpacing` 3، `settings_widgets.dart:571-579` | مطابق |
| حشو الصف | 24 أفقي / 16 رأسي (`0x7f070f85` / `0x7f070f89`) | `rowHorizontalPadding` 24 (`settings_widgets.dart:545-548`)، `_rowVerticalPadding` 16 (`:548`) | مطابق |
| ارتفاع الصف | 48 لسطر / 60 لسطرين | `_rowMinHeightOneLine` 48، `_rowMinHeightTwoLine` 60 (`settings_widgets.dart:541-542`) | مطابق |
| الأيقونة | 24dp بلون النص الثانوي | `Sizes.iconLg` 24 + `colors.textSecondary` (`settings_widgets.dart:552-556`) | مطابق |
| الفاصل | 0.5dp (ستايل `0x7f1503eb`) | `Sizes.hairlineDivider` (`settings_widgets.dart:459-466`) | مطابق |

التوكنز نفسها في `lib/theme/design_tokens.dart:813-828` (`SettingsType`).

## ٢. الوسائط: مفيش قيمة مقاسة، وده موثّق في الفولدر نفسه

- **شيت الإرسال/المرفقات**: `unverified.txt` §5 نصّه إن واتساب بيبني أزرار
  الشيت في الكود مش في `resources.arsc`، فمقاساتها مش موجودة في جدول
  الموارد. أي رقم يتحط لشيت المرفقات من الفولدر ده يبقى تخمين.
- **المعرض والعارض**: مالهم ذكر في الفولدر أصلًا.
- **اللي أكده `layouts.json`**: `res/hy8.xml` (الـlayout الوحيد اللي فيه
  `attach_picker_row`) هو `LinearLayout` واحد بـ`match_parent`/`wrap_content`
  و`gravity=center` و`clipChildren=false` — **مفيش أي زر أو مقاس جواه**،
  فمفيش رقم واحد يتحط للشيت من الفولدر. القيم الوحيدة القريبة هي زر
  المعرض في الكومبوزر `stub_gallery_btn` = 48×48 (`0x7f07044e` /
  `0x7f07044d`)، وده مطابق لـ48 اللي عندنا في الشيت (`Sizes.touchTargetMin`).
- القيم الوحيدة اللي تخص وسائط فعلًا هي قيم الفقاعة
  (`bubbleContentPaddingStart/End` 8، `bubbleContentMarginTop` 4،
  `bubbleSpacing` 4، `bubbleWrapperMargin` 8)، ودي بتتطبق على فقاعة الوسائط
  في الشات (`chat_media_bubble.dart`) مش على المعرض/العارض/الشيت.

## ٣. `curated_flutter_tokens.dart` مش مستخدم

`docs/whatsapp-spec/curated_flutter_tokens.dart` (كلاس `WaTokens`) مش
مستورد في أي ملف تحت `lib/`. القيم المقاسة متكررة يدويًا في
`design_tokens.dart`. القرار المطلوب من مالك المسار: نوصّله كـimport واحد
(مصدر واحد للحقيقة) ولا نشيله؟

## ٤. تصحيح WASPEC-001: الأفاتار ٤٨ مطابق، والـ٥٦ بتاع حاجة تانية

المراجعة دي كانت مبنية على إن `chatRowAvatarSize` = 56 مربوط بـ`contact_photo`.
بعد فك `res/h-y.xml` (الملف `layouts.json` في نفس الفولدر) الشجرة بتقول حاجة
تانية:

| العنصر في `res/h-y.xml` | العرض | الارتفاع | المصدر |
|---|---|---|---|
| `contact_selector` (FrameLayout) | 80dp | 76dp | `0x7f070937` / `0x7f070507` |
| `contact_photo` (WDSProfilePhoto) — الأفاتار الحقيقي | wrap_content | wrap_content | بلا dimen |
| `subgroup_contact_photo` (ViewStub) | 52dp | 56dp | `0x7f07034b` / `0x7f07034a` |

يعني **`0x7f07034a` (56) ارتفاع صورة المجموعة الفرعية، مش الأفاتار**. الأفاتار
نفسه بلا مقاس في الـlayout، والعمود اللي شايله عرضه 80dp، والـWDSProfilePhoto
مقاسه medium = 48 — وده اللي `Sizes.listAvatar` بيستخدمه فعلًا في
`chat_list_screen.dart:3107` و`new_group_screen.dart:37`.

الخلاصة: **صف قائمة المحادثات مطابق (48 = 48)، مفيش فرق يتصلح.** الـ52 في
`design/widgets/chat_row.dart:189` مش مسار القائمة الحقيقي — الويدجت ده
مستخدم في معرض التصميم (`design_gallery_page.dart`) بس، و52 هي عرض صورة
المجموعة الفرعية.

**عشان كده الـ٥٦ مش هيتحط على الأفاتار**: العمود 80dp = 16 + 48 + 16، و56
بتخرجه عن مقاسه. التصحيح اتسجّل في `flutter_mapping.md` (صف ٢) و
`PROVENANCE.md` و`curated_flutter_tokens.dart`.

## ٥. اللي محتاج قياس عشان نقدر نطابق فعلًا

`layouts.json` بقى في الفولدر (١٤ layout)، وفيه ٢٧٢ view id. **مفيش فيهم
ولا layout إعدادات**: البحث عن `settings` في كل الـids رجع صفر، والموجود
كومبوزر، شاشة المحادثة، صف قائمة المحادثات، لوحة الملصقات، صف شيت المرفقات،
والـFAB. شجرة `raw/` (والـAPK) لسه مش في الريبو.

عشان نطلع أرقام إعدادات ووسائط حقيقية محتاجين من اللي عنده الـAPK:

1. `aapt2 dump xmltree` على layouts الإعدادات (view ids زي `settings_row`،
   `settings_section`، `profile_photo`).
2. layouts شاشة المعرض/العارض.
3. قراءة أرقام الـdimen المرتبطة بكل attribute من `resources.arsc`.

من غير كده، أي مطابقة على الإعدادات والوسائط بتفضل مبنية على الأرقام
المقاسة اللي فوق (§1) بس.
=?UTF-8?q?=D8=AD=20WASPEC-001=20=D8=A8=D8=B9=D8=AF=20=D9=81=D9=83=20layou?=
=?UTF-8?q?ts.json=20=E2=80=94=20=D8=A7=D9=84=D8=A3=D9=81=D8=A7=D8=AA?=
=?UTF-8?q?=D8=A7=D8=B1=20=D9=A4=D9=A8=20=D9=85=D8=B7=D8=A7=D8=A8=D9=82?=
=?UTF-8?q?=D8=8C=20=D9=88=D8=A7=D9=84=D9=80=D9=A5=D9=A6=20=D8=A8=D8=AA?=
=?UTF-8?q?=D8=A7=D8=B9=20=D8=B5=D9=88=D8=B1=D8=A9=20=D8=A7=D9=84=D9=85?=
=?UTF-8?q?=D8=AC=D9=85=D9=88=D8=B9=D8=A9=20=D8=A7=D9=84=D9=81=D8=B1=D8=B9?=
=?UTF-8?q?=D9=8A=D8=A9?=
docs/whatsapp-spec/COVERAGE-settings-media.md |    58 +-
docs/whatsapp-spec/PROVENANCE.md              |    10 +-
.../whatsapp-spec/curated_flutter_tokens.dart |    12 +-
docs/whatsapp-spec/flutter_mapping.md         |     2 +-
docs/whatsapp-spec/layouts.json               | 26799 ++++++++++++++++
5 files changed, 26857 insertions(+), 24 deletions(-)
create mode 100644 docs/whatsapp-spec/layouts.json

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
وتحديد الفرق المفتوح الوحيد، وتسمية اللي محتاج قياس جديد.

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
- القيم الوحيدة اللي تخص وسائط فعلًا هي قيم الفقاعة
  (`bubbleContentPaddingStart/End` 8، `bubbleContentMarginTop` 4،
  `bubbleSpacing` 4، `bubbleWrapperMargin` 8)، ودي بتتطبق على فقاعة الوسائط
  في الشات (`chat_media_bubble.dart`) مش على المعرض/العارض/الشيت.

## ٣. `curated_flutter_tokens.dart` مش مستخدم

`docs/whatsapp-spec/curated_flutter_tokens.dart` (كلاس `WaTokens`) مش
مستورد في أي ملف تحت `lib/`. القيم المقاسة متكررة يدويًا في
`design_tokens.dart`. القرار المطلوب من مالك المسار: نوصّله كـimport واحد
(مصدر واحد للحقيقة) ولا نشيله؟

## ٤. الفرق الرقمي المفتوح الوحيد في الريبو (WASPEC-001) — خارج الإعدادات

أفاتار صف قائمة المحادثات:

| المصدر | القيمة |
|---|---|
| واتساب (`chatRowAvatarSize`، dimen `0x7f07034a` من `res/h-y.xml`) | **56** |
| `Sizes.avatarMd` (`design_tokens.dart:959`) — مستخدم في `design/widgets/chat_row.dart:189` | 52 |
| `Sizes.listAvatar` (`design_tokens.dart:977`) — مستخدم في `chat_list_screen.dart:3107` و`new_group_screen.dart:37` | 48 |

يعني الصف بيترسم بـ52 في مسار وبـ48 في مسار تاني، والاتنين مش 56. الصف ده
شغل مسار الشات، مسجّل هنا عشان ميتوهش، ومش متعدّل من الفرع ده.

## ٥. اللي محتاج قياس عشان نقدر نطابق فعلًا

الفولدر بيقول إن `layouts.json` و`raw/` (ومنهم الـAPK) **مش موجودين في
الريبو** (`PROVENANCE.md`). عشان نطلع أرقام إعدادات ووسائط حقيقية محتاجين
من اللي عنده الـAPK:

1. `aapt2 dump xmltree` على layouts الإعدادات (اللي فيها view ids زي
   `settings_row`، `settings_section`، `profile_photo`).
2. نفس الحاجة على شيت المرفقات (`attach_picker`) وشاشة المعرض/العارض.
3. قراءة أرقام الـdimen المرتبطة بكل attribute من `resources.arsc`.

من غير كده، أي مطابقة على الإعدادات والوسائط بتفضل مبنية على الأرقام
المقاسة اللي فوق (§1) بس.

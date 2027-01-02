# WhatsApp Android -> Flutter mapping

All numbers below come from `dimens.json` / `layouts.json` / `animations.json` in this folder. Each row names the resource id it came from. Nothing is estimated: where a component could not be tied to a resource, it is listed under "Unclassified" instead of being filled in.

## Conversion rules

| Android | Flutter |
|---|---|
| `dp` | `double` in logical pixels, used as-is (Flutter's logical pixel == Android dp) |
| `sp` | `TextStyle(fontSize: n)` (Flutter scales text with the system text scale, same as sp) |
| `ms` | `Duration(milliseconds: n)` |
| `#AARRGGBB` | `Color(0xAARRGGBB)`; fully opaque = `Color(0xFFRRGGBB)` |
| `pathInterpolator pathData` | `Cubic(x1, y1, x2, y2)` |
| `pathInterpolator controlX1/controlY1/controlX2/controlY2` | `Cubic(x1, y1, x2, y2)` (values are floats, see below) |
| `linearInterpolator` | `Curves.linear` |
| `@android:anim/...` reference | framework animation, not in the APK (name not available) |

## Composer / input bar (layout `res/kgv.xml`, id `composer_input_row`)

| Element (named view id) | Attribute | Android value | Resource | Flutter |
|---|---|---|---|---|
| `composer_input_row` (LinearLayout) | marginTop / marginBottom | 8dp | dimen `0x7f070fe2` | `EdgeInsets.symmetric(vertical: 8)` |
| `input_layout` (ConstraintLayout) | minHeight | 48dp | dimen `0x7f07044d` | `ConstrainedBox(minHeight: 48)` |
| `input_layout` | paddingStart / paddingEnd | 2dp / 3dp | dimen `0x7f070e25` (→`0x7f070feb`) / `0x7f070e24` | `EdgeInsetsDirectional.only(start: 2, end: 3)` |
| `input_layout` | marginStart | 8dp | dimen `0x7f070e23` (→`0x7f070fe2`) | `margin start 8` |
| `entry` (MentionableEntry = the text field) | paddingTop / paddingBottom | 4dp / 4dp | dimen `0x7f070e21` (→`0x7f070fe7`) | `EdgeInsets.symmetric(vertical: 4)` |
| `entry` | paddingEnd | 8dp | dimen `0x7f070e20` (→`0x7f070fe2`) | `end 8` |
| `camera_btn`, `mic_button`, `send_btn` | width / height | 48dp | dimen `0x7f0713b7` (buttons), `0x7f07044e` (camera) | `SizedBox(width: 48, height: 48)` |
| `mic_button`, `send_btn` | marginLeft / marginRight | 8dp | dimen `0x7f070e2c` (→`0x7f070fe2`) | `margin horizontal 8` |
| `composer` banner stubs | marginStart / marginEnd | 16dp | dimen `0x7f07140e` | `margin horizontal 16` |

The input bar background is a drawable resource (`0x7f080d8b`, a shape), not a flat colour; its corner radius is inside that drawable, which is WhatsApp artwork and is **not** reproduced here.

## Animation curves (from `res/interpolator/*.xml`)

| Resource | Definition | Flutter |
|---|---|---|
| `res/gzg.xml` (`fast_out_slow_in`) | control points (0.4, 0, 0.2, 1) | `Curves.fastOutSlowIn` |
| `res/gy2.xml`..`res/gy8.xml` (`m3_sys_motion_easing_*`) | control points stored in the XML as floats | read `controlX1/Y1/X2/Y2` from `animations.json`, each maps to `Cubic(...)` |
| `res/gzh.xml` | `linearInterpolator` | `Curves.linear` |
| `res/gzi.xml` | path `M 0,0 C 0.05,0 0.133333,0.06 0.166666,0.4 C 0.208333,0.82 0.25,1 1,1` | a 5-segment curve; Flutter `Cubic` can only hold 4 control points, so this one needs a `Curve` subclass to be exact |

## Animation durations (examples, all of them in `animations.json`)

| Resource | Animation | Duration |
|---|---|---|
| `res/o.xml` | `scale` 0.9 -> 1.0, pivot 50%/100% | 220ms |
| `res/o.xml` | `alpha` 0 -> 1 | 150ms |
| `res/r.xml` | `scale` 1.0 -> 0.9 | 220ms |
| `res/y.xml` | `alpha` 1 -> 0.8, repeat reverse | 700ms |
| `res/c0.xml` / `res/c1.xml` | `objectAnimator` `opacity`, `mtrl_fast_out_linear_in` / `mtrl_linear_out_slow_in` | 200ms |

Most `anim/` entries reference `@android:anim/...` interpolators (framework ids `0x010a00xx`), which are not shipped in the APK; the durations in the same files are real and are recorded.

## Unclassified (values present, component not proven)

The following resource groups are in `dimens.json` / `colors.json` but could not be tied to a widget without guessing. Grouped only by type and count:

- dimen: 5,164 total, 4,768 with no alias chain. Many are the same value reused across screens; the frequently repeated ones are `0x7f070fe2` = 8dp, `0x7f07044d`/`0x7f07044e` = 48dp, `0x7f07140e` = 16dp.
- color: 2,511 total, 1,059 flat hex values (the rest are ColorStateList XML files). Night values are in the `night` map of each entry.
- Layouts that contain `bubble_bg` (`res/h25.xml`, `h26`, `h27`, `h28`, `h29`, `h2_.xml`): decoded in `layouts.json` under `bubble_candidates`, but which one is the chat bubble in which state (incoming/outgoing/media) is not established from the resource table alone.

To classify a value: pick the view id from `raw/id_names.txt`, find the layout that contains it in `layouts.json` (or scan `raw/xmltree_layouts/`), and read the attribute's resource id back into `dimens.json`/`colors.json`.

---

# فروق تطبيقنا عن واتساب

المصدر عندنا: ريبو `messenger`، فرع `integration/next` (قراءة فقط، بدون أي تعديل). الثوابت من `lib/theme/design_tokens.dart`.
المصدر عند واتساب: من الـAPK الموثّق فوق، وأرقام الموارد مذكورة.
الترتيب بأثر الشكل: الأوضح أولًا.

| # | المكوّن | الخاصية | عندنا | عند واتساب | الفرق | مصدر واتساب |
|---|---|---|---|---|---|---|
| 1 | صف المحادثة (قائمة الدردشات) | ارتفاع الصف | 76 (`Sizes.listTileMinHeight`, design_tokens.dart:816) | **76dp** | **متطابق** | `res/h-y.xml` → dimen `0x7f070507` |
| 2 | صف المحادثة | قطر صورة جهة الاتصال | 48 (`Sizes.listAvatar`، مستخدم في `chat_list_screen.dart:3107`) | **48dp** في `contact_selector` عرضه 80dp (16+48+16) | **مطابق** | `res/h-y.xml`: `contact_photo` بلا مقاس ثابت (wrap_content) جوه `contact_selector` 80dp؛ الـdimen `0x7f07034a` (56) بتاع `subgroup_contact_photo` **مش** `contact_photo` — وعرضه `0x7f07034b` (52) |
| 3 | شريط الكتابة (الكومبوزر) | ارتفاع أدنى لحقل الإدخال | غير محدد (لم أستخرجه بعد من `chat_composer_bar.dart`) | **48dp** | يحتاج قياس | `res/kgv.xml` id `input_layout` → dimen `0x7f07044d` |
| 4 | شريط الكتابة | حجم أزرار الإرسال/الميك/الكاميرا | 48 (`Sizes.sendButton`, :876) | **48dp** | **متطابق** | `res/kgv.xml` → dimen `0x7f0713b7` (الأزرار)، `0x7f07044e` (الكاميرا) |
| 5 | شريط الكتابة | هامش أفقي حول أزرار الإرسال/الميك | 8 (`Space.u8`) | **8dp** | **متطابق** | `res/kgv.xml` → dimen `0x7f070e2c` → `0x7f070fe2` |
| 6 | شريط الكتابة | هامش رأسي لصف الإدخال | غير محدد | **8dp** | يحتاج قياس | `res/kgv.xml` id `composer_input_row` → dimen `0x7f070fe2` |
| 7 | شريط الكتابة | حشو حقل النص (رأسي) | غير محدد | **4dp** | يحتاج قياس | `res/kgv.xml` id `entry` → dimen `0x7f070e21` → `0x7f070fe7` |
| 8 | الفقاعة | نصف قطر الزوايا | 18 (`Radii.r18`, :1231) | **غير محدد** — خلفية فقاعة النص 9-patch مش قيمة في `resources.arsc`. اللي اتقاس: خلفية «فقاعة حدث» `android:radius = 8dp` | يحتاج تحليل 9-patch | `res/fcp.xml` → dimen `0x7f070482` |
| 9 | الفقاعة | حشو النص داخل الفقاعة | غير محدد | **8dp يمين/يسار، وmargin علوي 4dp** | يحتاج قياس | `res/h7k.xml` id `message_content` → dimens `0x7f07048c`/`0x7f070de1` و`0x7f071410` |
| 10 | الفقاعة | المسافة بين الرسائل | غير محدد | **4dp أسفل كل فقاعة** + هوامش 8dp حول wrapper | يحتاج قياس | `res/if6.xml` id `message_bubble_container` → `0x7f071410`؛ `res/h2-.xml` id `message_bubble_wrapper` → `0x7f071420` |
| 11 | الفقاعة | أقصى عرض | نسبة 0.78 من العرض بسقف 520 (`Layout.bubbleMaxWidthWide`) | **غير محدد** (محسوب في الكود مش في الموارد) | يحتاج تحليل smali | — |
| 12 | لوحة الملصقات | أصغر حجم بلاطة | 88 (`design_tokens.dart:927`) | غير مستخرج بعد | يحتاج قياس | — |
| 13 | الشريط العلوي للمحادثة | الارتفاع | غير محدد | غير مستخرج بعد (الـlayout موجود: `res/hyu.xml` عبر id `conversation_toolbar_stub`) | يحتاج قياس | `res/hyu.xml` |
| 14 | شيت المرفقات | صفوف/شبكة | غير محدد | غير مستخرج بعد (الـlayout موجود: `res/hy8.xml` id `attach_picker_row`) | يحتاج قياس | `res/hy8.xml` |
| 15 | زر المحادثة الجديدة | القطر/الهامش | غير محدد | غير مستخرج بعد (مرشّحات: `res/hb2.xml`, `hb3.xml`, `i2n.xml`, `i9x.xml`, `jtt.xml`, `lah.xml` فيها id `fab`) | يحتاج قياس | — |

## غير مصنّف
كل قيمة واتساب لسه بدون تصنيف مؤكد موجودة في `dimens.json` / `colors.json` بالـresource id. الصفوف 8–15 فوق **مش «قيم خاطئة» ولا «متطابقة»** — دي صفوف لسه محتاجة قياس؛ مسجّلة كده عشان محدش يبني قرار عليها.

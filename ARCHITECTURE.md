# خريطة المشروع — «رسايل»

الملف ده بيقولك الملف فين قبل ما تدوّر. حدّثه مع كل ملف جديد أو منقول.

## النطاقات

| المجلد | فيه إيه | القاعدة |
|---|---|---|
| `lib/config/` | `features.dart` (مفاتيح الميزات)، `oauth.dart` | أي مفتاح تشغيل/إيقاف بيتحط هنا |
| `lib/core/` | `design_tokens/` (كل الأرقام والألوان)، `flags/`، `haptics/`، `settings/` | مفيش منطق شاشة هنا |
| `lib/design/` | `app_errors`، `app_motion`، `formatters`، `ltr_text`، `numerals`، `app_text_scale`، `app_design` | أدوات عرض مشتركة |
| `lib/theme/` | `design_tokens.dart` (المصدر)، `app_theme.dart`، `palette_store.dart` | اللوحة والثيم |
| `lib/data/` | **١١٧ ملف** — الموديلات والمستودعات والخدمات والكاش | أكبر دين في المشروع، شوف «الدين» تحت |
| `lib/features/` | ١١ ميزة: auth, calls, chat, chats, common, lock, permissions, profile, settings, status, update | كل ميزة صندوقها |
| `lib/widgets/` | `design/` (Pressable، AppButton، AppCard، CollapseAway...) + عناصر مشتركة | أي عنصر في أكتر من ميزة |
| `supabase/` | ١٢١ ملف SQL مرقّم (`patch_001` … `patch_129`) | كل تعديل جديد = ملف مرقّم جديد، مفيش تعديل على القديم |
| `android/` | Kotlin للجسر الأصلي (إشعارات، رفع، أيقونة) | أي تعديل هنا لازم يتبني APK فعلي قبل الدمج |
| `test/` | وحدات + لقطات (shots) + قياسات | أي إصلاح باج بياخد تست بيفشل قبله ويعدي بعده |

## المسار اللي بيمشي فيه أي طلب

الشاشة (`lib/features/<x>/*_screen.dart`) ← المستودع (`lib/data/*_repository.dart`) ← Supabase / الكاش المحلي.
الشاشة مبتروحش للسيرفر مباشرة، والمصدر اللي بتقرا منه هو الكاش المحلي أولاً.

## أهم الملفات اللي بتتلمس كتير

- `lib/features/chat/chat_screen.dart` — ~٧٨٠٠ سطر. أكبر ملف وأكتر مكان بيتغيّر. أي شغل فيه يبدأ بقراءة المنطقة المطلوبة بس.
- `lib/features/chat/widgets/message_context_overlay.dart` — قائمة الضغط المطوّل.
- `lib/widgets/design/pressable.dart` — رد الضغط الموحّد لكل زرار وصف في التطبيق.
- `lib/data/media_cache.dart` + `lib/features/chat/cached_media_image.dart` — مسار الميديا.
- `lib/theme/design_tokens.dart` — كل رقم ولون. مفيش رقم في شاشة.

## الدين المعماري المعروف (مقصود، مش منسي)

1. **`lib/data/` مسطّح**: ١١٧ ملف في مجلد واحد بلا تقسيم. ده اللي بيخلي أي بحث بطيء. التقسيم المقترح لاحقًا: `data/models/`, `data/repositories/`, `data/services/`, `data/cache/` — بهجرة على مراحل، مش دفعة واحدة.
2. **`chat_screen.dart` أكبر من ٣٠٠٠ سطر** بقانون `AI_RULES.md`. تقسيمه لمكوّنات في `features/chat/widgets/` شغل مستقل.
3. **`supabase/` مش `migrations/`**: النظام مرقّم يدويًا (`patch_NNN`). شغّال، بس مش بيسمح بإعادة بناء القاعدة من الصفر بأمر واحد.

## إزاي تعرف إيه اللي اتغيّر امتى

- `KNOWN_BUGS.md` — كل عيب اتقفل وسببه الحقيقي، وكل عيب لسه مفتوح.
- `CHANGELOG.md` — إيه اللي دخل في كل بناء.
- تاريخ Git هو السجل التفصيلي؛ رسايل الكوميت مكتوبة بالسبب مش بالفعل.

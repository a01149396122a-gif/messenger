# خطة دمج نسخة واحدة للصاحب (integration/next)

الفرع: `integration/next` مبني على `release/0.3.133` (5282ec2).
الهدف: نسخة واحدة فيها كل حاجة، بدل ما الصاحب ينزّل أكتر من نسخة في يوم.

## الترتيب

| # | الفرع | ليه في الترتيب ده | التعارضات المتوقعة |
|---|-------|-------------------|--------------------|
| 1 | `design/polish` (fcc4c28) | مفيش تغيير بصري، بس موشن توكنز و design_lint وتاتش تارجتس — بيدخل قبل أي حاجة لمس الشاشات | `design_tokens.dart` (موشن جديد جنب التوكنز)، و`design_lint_test.dart` |
| 2 | `design/tokens-fix` | بيضيف التوكنز الناقصة ويصلّح تباين شيب التفاعل ويقوّي design_lint | `design_tokens.dart` (نفس الملف: خد الاتنين — توكنز + موشن)، وشاشات فيها قيم مثبتة |
| 3 | `design/chat-redesign` | إعادة تصميم الشاشة الأكبر — بعد ما التوكنز تستقر | `chat_screen.dart` (كبير)، `chat_bubble`/`media_viewer` |
| 4 | `fix/notif-*` (الإشعارات: device_id، قناة الاهتزاز، البادج، التجميع، لمّ المعدل) | مستقل عن الشاشات غالبًا | `notification_service`، `main.dart`، `push` functions |
| 5 | `feat/calls-mobile-data` | بعد الإشعارات عشان مفيش تداخل في `call_service` | `call_service.dart` (مع `fix-call-offer-before-mic` اللي دخل قبل كده) |
| 6 | `feat/app-lock` | قفل التطبيق (PIN + بيومترك + فترة سماح + استرجاع بكلمة السر) | `MainActivity` (لازم FlutterFragmentActivity لـlocal_auth — لازم نتأكد إن مفيش حاجة معتمدة على الـActivity العادي)، `app.dart`، صف جديد في الإعدادات → جولدن الإعدادات يتجدّد في CI |
| 7 | شاشة الاسترجاع (recovery) | شاشة جديدة: مفيش تعارض متوقع | `app.dart`، `auth` routes |
| 8 | `security/prelaunch-audit` (d07df30) | **آخر واحد وبس بعد ما السويتش يتقفل وpatch_094 يتطبّق** | `supabase_chat_repository.dart` (قنوات realtime private)، `supabase/` |

## قواعد الدمج

- بعد كل دمج: `flutter analyze --no-fatal-infos --no-fatal-warnings` — لازم 0 errors قبل اللي بعده.
- تعارض في `design_tokens.dart`: الاتنين بيتحفظوا (توكنز الفرع + سطور الموشن).
- تعارض في `chat_screen.dart`: بيتقري الاتنين ويتجمعوا، مش يتختار واحد — إلا لو الحالتين نفس السلوك بالظبط.
- أي فرع بيغيّر SQL: الملف بيتحفظ كتوثيق بس، مفيش خطوة migration بتتنفّذ (الباتشات متطبّقة على القاعدة الحية).
- ممنوع حذف تست أو تخفيفه عشان البوابة تعدّي.

## حالة التستات على 0.3.133 (111 ملف)

- 3 ملفات `@TestOn('browser')` مش بتشتغل على VM (exit 79) — محتاجة `--platform chrome`.
- 3 جولدن (settings_shots، media_send_shots، sign_in_field_shots) — drift بيئة.
- `audit/dead_controls_walk_test`: عيب في الأداة نفسها (بتدوس زرار المكالمة من غير Supabase.initialize، وتايمر مفتوح عند الـteardown).
- `chat_list_fab_overlap_test`: تعديل التست عندي (السحب بقى بيقع على عنصر بياكل الـgesture) — بيتصلّح بـ`scrollUntilVisible`.
- `list_and_gate_test` و`search_ui_test`: بيفشلوا على origin/main كمان.
- `receipts_presence_test`: بيفشل على فرعه f86acbf كمان.
- `disappearing_test`: RenderFlex overflow 49px — عيب تخطيط حقيقي في الفرع.
- `video_support_test`: فورمولا البِت ريت الجديدة متعارضة مع التست (19.2MB مقابل حد 6.6MB).
- `design_lint_test`: بيرصد قيم مثبتة في ملفات جت من فروع قديمة (image_compress، call_service، forward_picker، chat_screen).

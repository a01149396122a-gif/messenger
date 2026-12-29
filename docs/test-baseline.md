# Test baseline (65be6f4)

This file tracks known failures separately from new regressions. The first-observed date below is the date the failures were recorded against `65be6f4e4fbc5f74397f3ab1e8d0e6d0f9943550`.

| Test | File | Known failure / baseline reason | First observed |
|---|---|---|---|
| `chat_flow_test` (`تحويل ميديا بيعيد استخدام نفس مسار الملف — مفيش رفع تاني`) | `test/chat_flow_test.dart` | The forwarding test expects the sent media metadata to keep the original stored path; that expectation was reported failing. | 2026-12-28 |
| `qa_list_controls` (H4) | `test/qa_list_controls.dart` | H4 expects the `اتعلّمت مقروءة` confirmation toast after marking all chats read; the toast expectation was reported failing. | 2026-12-28 |
| `wa_chatlist_controls_test` (`الشارة والوقت من البيانات الحقيقية`) | `test/wa_chatlist_controls_test.dart` | The badge/time case searches for timestamp text containing `:` and was reported failing. | 2026-12-28 |
| `chat_menu_actions_test` (`«سجل المكالمات» في القائمة بيفتح الشاشة`) | `test/chat_menu_actions_test.dart` | The call-log menu action fails its existing screen-opening assertion; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `من قائمة المجموعة: «إبلاغ عن المجموعة» بيبعت نوع chat` | `test/report_test.dart` | The group-report assertion for payload type `chat` fails; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `من قائمة المحادثة: «إبلاغ عن الشخص» بيبعت نوع user` | `test/report_test.dart` | The user-report assertion for payload type `user` fails; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `خطأ حجم من غير حد معروف: مفيش رقم مخترع` | `test/upload_error_message_test.dart` | The unknown-size-limit message assertion fails; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `عشرين تنزيل = صفر كتابة لحد الدفعة` | `test/network_bytes_batch_test.dart` | The assertion that 20 downloads perform zero writes before batch flush fails; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `الكومبوزر على 320: الحقل مقروء والكاميرا في الشرائح` | `test/audit3/chat_screen_fixes_test.dart` | The 320dp composer and camera-chip layout assertion fails; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `هيدر التحديد من غير اختيار: «اختر رسايل» ومفيش صورة` | `test/audit3/chat_screen_fixes_test.dart` | The empty-selection header assertion fails; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `البحث من غير كتابة: مفيش «مفيش نتايج»` | `test/audit3/chat_screen_fixes_test.dart` | The empty-search case fails its assertion against a no-results state; independently reproduced unchanged on clean `79b5eca7` and `a6d83129`. | 2026-12-28 |
| `manual_unread_cleared_test` | `test/manual_unread_cleared_test.dart` | Reported as a partial `3/4` result. The recovered baseline note did not identify which case or assertion failed, so this entry must be refined when the current test log provides it. | 2026-12-28 |
| `statusAudienceLabel` | `test/status_composer_limits_test.dart` | Reported failing on clean `94b2dc0`; no specific assertion cause was included with the baseline report, so do not infer or fix it. | 2026-12-28 |
| `group_audit_fixes_test` (4 cases) | `test/group_audit_fixes_test.dart` | Reported failing on clean `4f531afe`; individual assertion names/reasons were not included in the report. Keep as baseline; do not fix. | 2026-12-28 |
| `system_message_menu_test` (one case) | `test/system_message_menu_test.dart` | Second test case reported failing on clean `4f531afe`; the exact case name/reason was not included. Keep as baseline; do not fix. | 2026-12-28 |
| `فلتر «تاريخ» في بحث المحادثة` | `test/audit/list_search_status_parity_test.dart` | The test cannot find «بحث في المحادثة» when tapping; reproduced on the pre-task base `1e58f72` and current `32694a9` with the same finder assertion. | 2026-12-30 |
| `تنقل الأسهم بين النتائج` | `test/audit/list_search_status_parity_test.dart` | The test cannot find «بحث في المحادثة» when tapping; reproduced on the pre-task base `1e58f72` and current `32694a9` with the same finder assertion. | 2026-12-30 |
| `جرد شاشات الإعدادات` | `test/audit/settings_inventory_test.dart` | Flutter test teardown reports a pending Timer after widget disposal; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |
| `E2 «جهات الاتصال» في قائمة ⋮` | `test/qa_contacts_entry_test.dart` | The test cannot find «جهات الاتصال» when tapping the overflow entry; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |
| `R3 «+» بيفتح شاشة القوائم` | `test/qa_list_chips_ref_test.dart` | After tapping «+», no `ListsSettingsScreen` is found; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |
| `R7 «أضف للمفضلة» بتضيف والشريحة بتفلتر` | `test/qa_list_chips_ref_test.dart` | The test cannot find «أضف للمفضلة» when tapping; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |
| `F5 صف الأرشيف بيظهر ويختفي مع الأرشفة` | `test/qa_list_filters_test.dart` | The test cannot find «أرشفة» when tapping; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |
| `الإبلاغ عن مجموعة من قائمتها بيبعت نوع chat` | `test/qa_settings_more_test.dart` | `ensureVisible` throws `StateError: No element`; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |
| `البحث بيلاقي «قفل» ويفتح قفل التطبيق` | `test/qa_settings_more_test.dart` | Flutter test teardown reports a pending Timer after widget disposal; reproduced on `1e58f72` and `32694a9`. | 2026-12-30 |

## Update rule

After each UI delta, compare the changed test results with this baseline and update this table. Any newly failing test, a changed reason for a listed failure, or a failure that becomes fixed is a gate: stop before applying the next delta and report the comparison. Do not treat a failure as baseline merely because its name appears here; the current result and the reason must still match the recorded entry.

## تصنيف فشل اللقطات (goldens) — ٢٨/١٢

الجدول ده مش فشل معروف: ده **تصنيف كل عائلة لقطات فاشلة وسببها**، مقاس على `48d112d2`
(آخر بيسلاين CI: ٣٦٣ فشل / ١٤٩ ملف، منها ~١٢٩ في ٤١ ملف لقطات). الغرض إن أي حد يعيد
رسم اللقطات بعد كده يمشي على سبب مكتوب، مش على `--update-goldens` جماعي.

### أ) جولدن stale — يتعاد رسمه على الـCI بسبب مكتوب

| العائلة | العدد | السبب المكتوب |
|---|---|---|
| `chat_states_shots` | ٨ | ارتفاع سطر النص 1.374 → 1.73 (`39f1e277`). كل فقاعة +٦px، والقايمة +٤٨px. |
| `p27_parity_shots` (ما عدا `album_row`) | ٩ | إعادة تصميم الكومبوزر (`61079e9a`: الكاميرا على كل عرض + `CameraGlyph`) + ارتفاع السطر (`39f1e277`). |
| `press_shots` | ٦ | نفس السببين. النسبة ثابتة ١٧.٦–١٨.٥٪ على الستة = تغيير شامل واحد. |
| `audit_shots` | ١٣ | **بيئة**: الفروق موجودة على كوميت الجولدن نفسه (٠.٠٩–١٥.٤٥٪) وبتكبر مع كمية النص = مقاسات خط/كسر أسطر مختلف بين منصة التوليد والـrunner. |
| `wa_chatlist_states_shots` (حالات `empty`/`loading`/`error`) | ٣ | بيئة (٠.٩٩٪). |

### ب) ماستر بايظ — يتشال ويتولّد من جديد، مش يتحدّث

الصور دي فرقها كبير **على كوميت الجولدن نفسه** (`dcd8a434`)، يعني مش متولّدة من الكود اللي في نفس الكوميت.

| الصورة | الفرق على كوميت الجولدن | الحالة |
|---|---|---|
| `shots/p27/album_row.png` | 36.74٪ | الماستر ناقص كارت المستند اللي في الـfixture من نفس الكوميت (`p27_parity_shots_test.dart:617-620`). |
| `wa_list_state_default/long/320_s13/long_320_s13` | 6.6–10.4٪ | ماستر بايظ. |
| `fixshots/chatlist_360x640` · `chatlist_390x844` · `menu_390x844` | 5.0–7.3٪ | ماستر بايظ. |

### ج) مش لقطات أصلًا — تست بايظ

| العائلة | العدد | الحالة |
|---|---|---|
| `settings_shots` | ١٣ | كلهم بيفشلوا بـ`Bad state: No element` جوه `dragUntilVisible`: التست بيدوّر على صفوف اتشالت/اتغيّرت في الإعدادات. **الصور سليمة؛ التست هو اللي محتاج يتحدّث.** |

### قواعد التشخيص

1. **الفرق على كوميت الجولدن هو الحكم الأول.** شغّل نفس التست على الكوميت اللي حفظ الصورة
   في `git worktree` منفصل (**مش `git checkout` في شجرة الشغل** — ده بيمسح الشغل غير المتكومّت).
   صفر = صورة سليمة والفرق تغيير كود بعده. كبير = ماستر بايظ.
2. **نسبة ثابتة على صور مختلفة = تغيير شامل واحد** (ارتفاع سطر، حشو، مقاس أيقونة) — دوّر على
   كوميت واحد، مش على عشرة أسباب.
3. **الفرق بيكبر مع كمية النص = بيئة/خط.** الحل: توليد على نفس الـrunner اللي بيختبر
   (`.github/workflows/update-goldens.yml`).
4. **افصل الفشل السلوكي من البصري قبل أي رسم.** `Bad state` أو `Expected≠Actual` = تست أو سلوك،
   مش صورة. إعادة رسم صورة حالتها السلوكية اتغيّرت = تسجيل تغيير كأنه صح.

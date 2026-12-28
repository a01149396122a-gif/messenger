# Test baseline (65be6f4)

This file tracks known failures separately from new regressions. The first-observed date below is the date the failures were recorded against `65be6f4e4fbc5f74397f3ab1e8d0e6d0f9943550`.

| Test | File | Known failure / baseline reason | First observed |
|---|---|---|---|
| `chat_flow_test` (`تحويل ميديا بيعيد استخدام نفس مسار الملف — مفيش رفع تاني`) | `test/chat_flow_test.dart` | The forwarding test expects the sent media metadata to keep the original stored path; that expectation was reported failing. | 2026-12-28 |
| `qa_list_controls` (H4) | `test/qa_list_controls.dart` | H4 expects the `اتعلّمت مقروءة` confirmation toast after marking all chats read; the toast expectation was reported failing. | 2026-12-28 |
| `wa_chatlist_controls_test` (`الشارة والوقت من البيانات الحقيقية`) | `test/wa_chatlist_controls_test.dart` | The badge/time case searches for timestamp text containing `:` and was reported failing. | 2026-12-28 |
| `manual_unread_cleared_test` | `test/manual_unread_cleared_test.dart` | Reported as a partial `3/4` result. The recovered baseline note did not identify which case or assertion failed, so this entry must be refined when the current test log provides it. | 2026-12-28 |
| `statusAudienceLabel` | `test/status_composer_limits_test.dart` | Reported failing on clean `94b2dc0`; no specific assertion cause was included with the baseline report, so do not infer or fix it. | 2026-12-28 |

## Update rule

After each UI delta, compare the changed test results with this baseline and update this table. Any newly failing test, a changed reason for a listed failure, or a failure that becomes fixed is a gate: stop before applying the next delta and report the comparison. Do not treat a failure as baseline merely because its name appears here; the current result and the reason must still match the recorded entry.

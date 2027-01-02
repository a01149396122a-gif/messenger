# Schema drift — ٢٠٢٧-٠١-٠١

**الحالة: اتقفل.** كل دالة لايف في `public` بقى ليها تعريف في الفرع.

## اللي اتعمل
اتجمعت الـ٣٤ دالة اللي كانت لايف بس من القاعدة نفسها (`pg_get_functiondef` حرفي
+ `proacl` الحقيقي) في patches متسلسلة:

| patch | المحتوى |
|---|---|
| `patch_192_media_read_batch.sql` | `media_read_batch` |
| `patch_193_live_functions_chat.sql` | leave_chat · rename_username · list_blocked_users · message_preview · chat_ceilings · chat_open_state · toggle_status_reaction · ar_norm |
| `patch_194_live_functions_mark_read.sql` | mark_read_batch · mark_delivered_batch · mark_chats_read · mark_read_with_ceiling |
| `patch_195_live_functions_boot.sql` | boot_snapshot · boot_extras |
| `patch_196_live_functions_media.sql` | media_reserved_bytes · sweep_expired_media · sweep_open_calls · retry_push · upload_start_rate_ok |
| `patch_197_live_functions_link_preview.sql` | get_link_preview · link_preview_hash · link_preview_key |
| `patch_198_live_functions_flags.sql` | allow_new_signup · app_update_feed · app_remote_config_guard_secrets · publish_app_update · profile_avatar_url · profile_last_seen_at |
| `patch_199_live_triggers.sql` | tg_broadcast_typing · tg_call_blocked · tg_call_set_duration · tg_messages_unread_count · tg_sticker_pack_limit |
| `patch_200_stickers_content_hash.sql` | عمود `stickers.content_hash` + `stickers_pack_hash_idx` |

**التحقق:** أعدت المقارنة بعد الإضافة — **صفر** دالة لايف من غير تعريف في الفرع
(بعد استبعاد دوال إكستنشن pg_trgm).

**اختبار syntax:** كل patches ١٩٢–٢٠٠ اتشغّلوا جوه `begin; … rollback;` على
القاعدة اللايف → `SYNTAX_OK` (اتنفّذوا واترجّعوا، مفيش أي تغيير اتحفظ).
⚠️ أول محاولة فشلت لأن أول نسخة من الدوال اتجمعت من الجدول في الداشبورد **والأسطر
اتسطّحت** — تعليقات `--` كانت بتبلع الكود اللي بعدها. اتصلحت بإعادة سحب النص
بفاصل `<<<NL>>>` واسترجاع الأسطر. **أي حد بياخد SQL من جدول نتائج في الداشبورد
لازم يعمل كده**، وإلا بياخد جسم دالة ناقص من غير ما يبان.

## بنود مفتوحة لعبدالله (مش عيوب، أسئلة)

1. **`anon:EXECUTE` على `app_update_feed()`** — موجود لايف ومسكّن زي ما هو.
   تغييره قرار أمني (بيتحكم في feed التحديثات للزوار). متسجل، مش متغيّر.
2. **٣ دوال معرّفة في الفرع ومش لايف:** `mark_delivered_server`,
   `settings_own_read_progress`, `settings_visible_receipt` — الأسماء بتوحي إن
   حد كان شغال عليهم وسبهم. مش هنشيلهم؛ السؤال: تتشال ولا تكمّل؟

## لسه مسجّل هنا (مش اتشال، بقرار)
معرّفة في الفرع ومش لايف: `mark_delivered_server`, `settings_own_read_progress`,
`settings_visible_receipt`. مش هنشيلها — ممكن تكون لسه متكتبتش أو اتشالت بقصد؛
الشيل محتاج موافقة.

---
## الطريقة الأصلية (للمرجع)
الطريقة: قايمة دوال `public` من القاعدة اللايف (`pg_proc`) اتقارنت بأي
`create [or replace] function` في `supabase/*.sql` على فرع **audit/prod-readiness**
(١٧٦ دالة معرّفة في الريبو، ٢٣٨ دالة لايف منها ~٥٥ دوال من إكستنشن pg_trgm).

**ملاحظة:** المقارنة على فرع واحد. ممكن دالة تكون معرّفة على فرع تاني من الـ٣٠٠
فرع ومش مدموجة — فالقايمة دي معناها «مش في الفروع اللي المفروض نبني منها»، مش
بالضرورة «مفيش حد كتبها».

## دوال لايف ومفيش ليها تعريف في الريبو (34)

- `allow_new_signup`
- `app_remote_config_guard_secrets`
- `app_update_feed`
- `ar_norm`
- `boot_extras`
- `boot_snapshot`
- `chat_ceilings`
- `chat_open_state`
- `get_link_preview`
- `leave_chat`
- `link_preview_hash`
- `link_preview_key`
- `list_blocked_users`
- `mark_chats_read`
- `mark_delivered_batch`
- `mark_read_batch`
- `mark_read_with_ceiling`
- `media_read_batch`
- `media_reserved_bytes`
- `message_preview`
- `profile_avatar_url`
- `profile_last_seen_at`
- `publish_app_update`
- `rename_username`
- `retry_push`
- `sweep_expired_media`
- `sweep_open_calls`
- `tg_broadcast_typing`
- `tg_call_blocked`
- `tg_call_set_duration`
- `tg_messages_unread_count`
- `tg_sticker_pack_limit`
- `toggle_status_reaction`
- `upload_start_rate_ok`

## عمود لايف ومفيش ليه patch

- `stickers.content_hash` — موجود على القاعدة، مفيش أي patch في الريبو بيعمله.

## معرّفة في الريبو ومش لايف (4)

- `mark_delivered_server`
- `private`
- `settings_own_read_progress`
- `settings_visible_receipt`

(أغلبها على الأرجح من فروع تانية أو اتشالت/اتسمّت تاني — بس تستاهل مراجعة،
لأن نفس النوع ده هو اللي خلّى patch_063 يتسجّل «متطبّق» وهو مش متطبّق.)

# Schema drift — ٢٠٢٧-٠١-٠١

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

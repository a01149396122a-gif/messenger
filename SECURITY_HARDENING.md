# تقوية أمنية — بنود مفتوحة

مصدر الأرقام: قراءة **للقراءة بس** على القاعدة الحيّة (`db-inspect`، رن
`53153186419`، `default_transaction_read_only=on`) — مش تقديرات من الريبو.

## ١) `search_path` على الدوال `SECURITY DEFINER`

- على القاعدة **١٩١** دالة `SECURITY DEFINER`. **مفيش ولا واحدة من غير
  `search_path`** (الشرط اللي بيفشل الحارس).
- التوزيع: **١٣٤** على `public, pg_temp` · **٤٧** على `''` · **١٠** على
  `public` لوحده (`account_can_send`, `admin_my_role`, `app_update_feed`,
  `is_app_owner`, `is_app_staff`, `media_read_batch`, `my_account_state`,
  `publish_app_update`, `tg_block_signup_phone`, `tg_chat_default_disappearing`).
- المراجع جوّه الدوال دي مؤهّلة `public.*`، مفيش SQL ديناميكي، ومفيش
  `create temp` في باتشات ١٩٣..٢٠٣ → الفاضي (`''`) **مش** بيقفل ثغرة قايمة
  هنا، هو بس الصيغة الأشد.
- **يتثبّت على `''` أول مرة نلمس القاعدة** (تغيير ١٤٤ دالة على قاعدة شغالة
  مش مستاهل مخاطرة لوحده).

## ٢) `EXECUTE` للعامة (`grantee = 0`) — مفتوح

أربع دوال تطبيق بتتنفّذ من `PUBLIC` ضمنيًا (مش من `anon` صريح):
`app_remote_config_guard_secrets` · `ar_norm` · `ar_norm_digits` ·
`tg_call_session_touch`. لازم `revoke ... from public` — **مش متعمل** لحد
ما القرار يتاخد.

## ٣) `anon` على القاعدة

`app_update_feed` (لازم: فحص التحديث قبل الدخول) و`username_available`
(لازم: التسجيل). مفيش غيرهم.

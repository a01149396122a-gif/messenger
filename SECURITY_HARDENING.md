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

## ٢) `EXECUTE` للعامة (`grantee = 0`) — migration مكتوبة، **غير مطبّقة**

`supabase/patch_204_hardening_revoke_public_functions.sql` (DRAFT) ·
رجوعها `..._ROLLBACK.sql`.

الأربع دوال **مش `SECURITY DEFINER`** — دوال عادية واخدة الصلاحية الافتراضية
بتاعة Postgres:

| الدالة | بتعمل إيه | خطر النداء المباشر |
|---|---|---|
| `ar_norm(text)` | تطبيع نص عربي (تشكيل/ألف/ياء/تاء/تصغير) | صفر — دالة نص بحتة |
| `ar_norm_digits(text)` | نفسها + أرقام عربية-هندية | صفر — نفس السبب |
| `tg_call_session_touch()` | `new.updated_at := now()` | صفر — `RETURNS trigger`، المحرّك بيرفض نداءها بره التريجر |
| `app_remote_config_guard_secrets()` | بترفض payload فيه مفتاح شكله سر | صفر — نفس السبب |

الـmigration بتسحب من `public` وتدي `authenticated, service_role` للنصّيتين
(`ar_norm_digits` مستخدمة في تعبير index، وصلاحية الدالة بتتفحص للمستخدم
اللي بينفّذ الاستعلام — السحب من غير grant بيكسر البحث)، وبنسحب من غير grant
للدالتين التريجر.

## ٣) إزاي أي حد بعدنا يطبّق migration على اللايف

**الـCI مش هو المسار.** `SUPABASE_DB_URL` في سيكرتس الريبو **قراءة فقط** —
الدليل: `db-apply-180` بيفشل بـ
`ERROR: cannot execute DROP POLICY in a read-only transaction` (رن
`53153315477`). أي workflow بيحاول يكتب على القاعدة بيفشل، وده مقصود.

المسار الفعلي:
1. الملف بيتكتب ويراجع في الريبو (`scripts/new_sql_patch.sh` بيحجز الرقم
   وبيكتب الـrollback معاه).
2. بيتنفّذ من **Supabase SQL Editor** على القاعدة (مش من الـCI).
3. بيتسجل صف في `public.schema_migrations` بنفس اسم الملف.
4. `db-parity` (أسبوعي أو يدوي) بيأكد إن الريبو والحيّ مطابقين بعد التطبيق.


أربع دوال تطبيق بتتنفّذ من `PUBLIC` ضمنيًا (مش من `anon` صريح):
`app_remote_config_guard_secrets` · `ar_norm` · `ar_norm_digits` ·
`tg_call_session_touch`. لازم `revoke ... from public` — **مش متعمل** لحد
ما القرار يتاخد.

## ٤) `anon` على القاعدة

`app_update_feed` (لازم: فحص التحديث قبل الدخول) و`username_available`
(لازم: التسجيل). مفيش غيرهم.

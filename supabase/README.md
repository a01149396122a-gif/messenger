# قاعدة البيانات — ملفات الترحيل (migrations)

الترتيب اللي بيتبني بيه المشروع من الصفر، بنفس ترتيب التطبيق على قاعدة الإنتاج:

```
000a_schema.sql                     السكيما الأساسية (الجداول + RLS + الدوال + view + التريجرات)
000b_private_schema_push_config.sql schema private + private.push_config + pg_net
patch_001_security.sql              rate limit + حراس التعديل + الدوال + تريجر الإشعارات
patch_002_hardening.sql             الحظر + أعمدة غير قابلة للتغيير + RLS للريل تايم
patch_003_features.sql              view chat_list + mark_read + app_config + باكت التخزين
patch_004_guards.sql                حراس الإدخال (المرسل، seq، العضوية)
005_file_voice_migration.sql        توسيع أنواع الرسائل + الباكت 10 ميجا
patch_006_revision.sql              عمود revision + السيكوينس + التريجر + الفهرس
patch_007_typing_voice.sql          سياسة بث typing + نوع voice
patch_008_invites.sql               الدعوات + allowed_users + claim_username
patch_009_mute_pin.sql              الكتم والتثبيت + my_chat_flags
patch_010_invite_fixes.sql          تصحيحات الدعوات واسم المستخدم
patch_011_contacts.sql              بصمة الرقم + match_contacts
patch_012_contacts_cap_order.sql    ترتيب ثابت قبل القص في match_contacts
patch_013_clear_and_star.sql        المسح عندي + المحفوظات
patch_014_revision_seq_grant.sql    grant على messages_revision_seq (إلزامي)
patch_015_reactions.sql             message_reactions + toggle_reaction + النشر للريل تايم
patch_016_signup_errors.sql         handle_new_user بأخطاء عربية + username_available
patch_017_realtime_send_guard.sql   عزل realtime.send في تريجرين البث (احتياطي)
patch_018_realtime_message_trigger.sql ربط البث بالجدول: تريجر إدخال + تريجر تعديل
patch_019_phone_hash_pepper.sql     بصمة الرقم بقت في private.phone_hashes بسر من السيرفر
patch_020_invite_wall.sql           بوابة الدعوة بقت في RLS و RPCs مش في الواجهة بس
patch_021_soft_delete_and_preview.sql  مسح metadata مع الحذف + منع تسريب معاينة محادثة ممسوحة
patch_022_chat_media_hardening.sql  قائمة أنواع مسموحة للباكت + سياسة حذف + تنظيف المرفقات اليتيمة
patch_023_stickers.sql              الستيكر: باكت + 3 جداول + RLS + نوع رسالة sticker (الواجهة لسه)
patch_024_wallpapers.sql            خلفية المحادثة لكل مستخدم: عمود + RPC + my_chat_flags بياخد wallpaper
patch_083_pinned_presence_and_status_media.sql  my_pinned_messages + chat_presence (كانوا ناقصين) + تنظيف ميديا الحالات من B2
patch_084_b2_usage_cron.sql       قياس استهلاك B2 مرة كل يوم (كان بالنداء اليدوي بس)
patch_085_perf_indexes.sql         فهرسين بعد قياس أداء: activity_pings(user_id, created_at) و allowed_emails(lower(email))
patch_086_rls_initplan_and_outbox_cap.sql  is_allowed مرة واحدة لكل استعلام + dispatch(5) في مسار حفظ الرسالة
```

`005_file_voice_migration_rollback.sql` مش جزء من الترتيب — ده رجوع للخلف لو احتجناه.

## ملاحظة مهمة: الملفات دي بأثر رجعي (retroactive)

كل الملفات من `000a` وطالع **اتطبقت على قاعدة البيانات الحية قبل ما تتضاف للمستودع**.
النص اللي جوه كل ملف هو النص اللي اتشغّل فعلاً في الإنتاج، مش نسخة منظّمة بعده.
الترتيب فوق هو ترتيب التطبيق الحقيقي.

- `000a` و `000b` و `005` وكل `patch_00N` من 006 لـ 016: النص الفعلي اللي اتنفّذ.
- `patch_014` مش تحسين اختياري: من غيره كل إدخال رسالة بيفشل بـ
  `42501 permission denied for sequence messages_revision_seq`، لأن
  `patch_006` حطّ default على العمود بس ما دّاش صلاحية `usage` للـ sequence.
- `patch_015` بيعرّف `message_reactions` — العميل بيعتمد عليه من نسخة 0.3.7.
- المسودات القديمة اللي كانت في المستودع قبل التوثيق اتنقلت لـ `superseded/`
  ومعاها جدول بيقول كل واحدة محل إيه.
- `patch_024` ما اتشغّلش زي ما كتبته: `create or replace` مش بيقدر يغيّر نوع
  إرجاع دالة موجودة (42P13)، فالـ `my_chat_flags()` اتعملها `drop function`
  قبلها — والـ drop بيمسح الـ grants معاه، فالـ grant بعدها مش زيادة. النص
  هنا هو اللي اتشغّل فعلًا.
- `patch_023` اتطبّق مرتين: النسخة الأولى فشلت في 3 حاجات (ترتيب السياسات قبل
  الجداول، عمق المجلد 3 بدل 2، واسم غير مؤهّل جوه الاستعلام الفرعي)، والملف
  هنا هو النص الحي بعد التصحيح. **الواجهة بتاعة الستيكر لسه مش مبنية.**
- `patch_018` بإصدارين تريجر: تريجر واحد بـ WHEN بيشاور على OLD في INSERT
  بيرفضه Postgres بـ 42P17، فالنسخة اللي اتشغّلت منفصلة (إدخال + تعديل).
- `patch_019` بيخلّي `profiles.phone_hash` فاضي للأبد؛ البصمات في
  `private.phone_hashes` والسر في `private.app_secrets`. عقد `match_contacts`
  للعميل زي ما هو: بيرجّع بصمة الإدخال بتاعتك.
- `patch_017` **احتياطي مش إصلاح خطأ حي**: `realtime.send` جوه Supabase بيلفّ
  الـ insert بتاعه في معالج استثناء وبيطلع تحذير بدل ما يفشل، فالبث ما كانش
  بيوقف حفظ رسالة أبدًا على المنصة دي. العزل في التريجر بيسيب السلوك صريح
  في كودنا بدل ما يعتمد على ضمان داخلي مش موثّق.

من هنا ورايح: أي تغيير في السكيما يتكتب كملف مرقّم جديد في المستودع **قبل** ما يتشغّل،
والملف اللي بيتشغّل هو اللي بيتكوميت زي ما هو.

## اختبار الصلاحيات

`test_rls.sql` سكربت يدوي: بياخد 3 أرقام مستخدمين من Authentication → Users،
وبيختبر 11 حالة (غريب، قارئ، انتحال، آخر مالك…) وبيرجّع كل حاجة زي ما كانت.
بيتقرأ آخر الملف عشان تعرف معنى كل سطر ناتج.

## patch_088 (مطبّق على القاعدة الحية 2026-12-21)

`patch_088_forwarded_media_read.sql` بيسمح بقراءة ملف من `chat-media` لأي عضو
في محادثة **فيها رسالة حيّة** مسارها هو نفس مسار الملف. ده اللي بيخلي
تحويل صورة/فويس/ملف لمحادثة تانية يحفظ نفس الملف بدل ما يترفع نسخة جديدة.
مفيش توسيع: مسار مش مربوط برسالة في محادثة انت عضو فيها يفضل ممنوع.
التراجع: `patch_088_forwarded_media_read_ROLLBACK.sql` (اتجرب: السلوك القديم رجع فورًا).

## patch_097 / patch_098 (أداء، من فرع الإشعارات)

- `patch_097_touch_last_seen_throttle.sql`: `touch_last_seen()` بتعمل UPDATE بس لو
  `last_seen_at` أقدم من ٢٥ ثانية (العميل بينبض كل ٢٠). مسار التخطي 0.40ms مقابل
  8.33ms للمسار اللي فيه UPDATE.
- `patch_098_telemetry_retention.sql`: `private.purge_old_telemetry` + كرون يومي
  04:47 UTC: activity_pings ٣٠ يوم، push_sent ٩٠، b2_usage سنة.

الرقمين اتحوّلوا من 087/088 لأن الأرقام دي كانت مستخدمة (phone_discovery وforwarded_media).

## patch_099 (تنظيمي)

`patch_099_realtime_topic_fn.sql` كان اسمه `patch_095_realtime_topic_fn.sql`، والرقم 095
كان مستخدم كمان في `patch_095_device_identity.sql`. المحتوى زي ما هو، الاسم بس اتغيّر.

## patch_100 – patch_107 (خريطة الأرقام)

- `patch_100_status_media_auth.sql`: توثيق مسارات ميديا الحالات.
- `patch_101_status_server_timestamps.sql`: وقت الإنشاء/الانتهاء من السيرفر.
- `patch_102_statuses_realtime.sql`: ريل تايم لجدول الحالات.
- `patch_103_privacy_settings_realtime.sql`: ريل تايم لإعدادات الخصوصية.
- `patch_104_archive.sql`: أرشفة المحادثات.
- `patch_105_search_in_chat.sql`: البحث جوه المحادثة.
- `patch_106_mark_unread_group_description.sql`: «مقروء/غير مقروء» + وصف المجموعة.
- `patch_107_group_system_messages.sql`: رسايل نظام للمجموعات. كان اسمه
  `patch_097_group_system_messages.sql` والرقم 097 كان مستخدم في
  `patch_097_touch_last_seen_throttle.sql`. المحتوى زي ما هو، الاسم بس اتغيّر.


## patch_113 (ACK الرنين)

- `patch_113_call_ring_ack.sql`: بيوسّع قيد `kind` على `call_signals` بنوع جديد
  `ringing`. جهاز المستلم بيبعته أول ما شاشة المكالمة تظهر عنده فعلًا، والمتصل
  بيحوّل حالته من «جاري الاتصال…» لـ«بيرن…» لما الإشارة توصل. لو الباتش ما
  اتشغّلش، المتصل يفضل على «جاري الاتصال…» لحد ما الطرف التاني يرد، والمكالمة
  نفسها شغالة عادي (التراجع مكتوب جوه الملف).

## patch_128 — محرّك التحكم عن بُعد وصلاحيات المالك (الجزء ٣ من البريف)

`patch_128_remote_config_admin.sql`: `app_admins` (مصدر الحقيقة الوحيد للصلاحية)،
`app_remote_config` (صف `global` واحد + `config_version` بيتزوّد لوحده)،
`client_error_logs`، `user_badges`، والدالتين `is_app_owner()` و `is_app_staff()`
مع كل سياسات الـ RLS. آمن يتشغّل أكتر من مرة.

**الترتيب اللي لازم يتحترم:**

1. **نسخة احتياطية الأول.** شغّل `backup-db.yml` (أو `pg_dump` بالإيد) ونزّل
   الـ artifact. مفيش ترحيل قبل النسخة دي، حتى لو الملف «بيتكرر بأمان».
2. **`patch_128` بعد `patch_127`.** الرقم 128 كان فاضي وقت كتابته. لو حد أخد
   الرقم ده لباتش تاني، خُد الرقم اللي بعده وبدّل الاسم في الـ workflow.
3. **بعد `patch_091` بالترتيب الطبيعي، وبعده متشغّلش 091 تاني.** `patch_091`
   بيسحب `execute` من كل دوال `security definer` في `public`. الدالتين
   `is_app_owner()` و `is_app_staff()` محتاجين `execute` للـ `authenticated`
   (الـ RLS بتتقيّم بصلاحيات اللي بيسأل)، فلو 091 اتعاد تشغيله بعد 128،
   **لازم يتعاد تشغيل 128 بعده** عشان الـ grant يرجع. من غير الـ grant،
   أي كتابة إدارية، وأي قراءة على `app_admins` أو `client_error_logs`،
   بترجع `42501 permission denied for function`. (قراءة `app_remote_config`
   بتفضل شغالة لأن سياستها `using (true)` من غير أي دالة.)
4. **حدّد المالك مرة واحدة** بعد الترحيل، من SQL Editor (مش من التطبيق):

   ```sql
   insert into public.app_admins (user_id, role)
   values ('<auth-uuid-بتاعك>', 'owner')
   on conflict (user_id) do update set role = 'owner';
   ```

5. **متلمسش صف المالك الأخير.** مفيش حارس بيمنع حذف آخر `owner` في الجدول؛
   لو اتمسح، مفيش أي حد يقدر يكتب إعدادات أو يمنح شارات لحد ما ترجّعه من
   SQL Editor.
6. **التطبيق مش بيمسك `service_role`.** كل الكتابة الإدارية بتمر من RLS،
   والفحص في Postgres. متحطش المفتاح ده في أي مكان في `lib/`.

**اللي مقصود إنه مش في الباتش:** `app_announcements` و `app_asset_catalog`
(نفس سيكشن البريف) وباكت `public_branding` — دول شغل منفصل.

**`anon` مش بياخد أي صلاحية على أي جدول هنا.** `app_config` القديم (patch_003)
زي ما هو: `select` للـ `authenticated` بس. النتيجة إن الإعدادات بتتقرا بعد
تسجيل الدخول، زي بوابة التحديث الحالية بالحرف. لو عايز شاشة الصيانة تظهر
قبل تسجيل الدخول، ده سطر واحد في باتش جديد:

```sql
grant select on public.app_remote_config to anon;
```

**التطبيق على القاعدة:** `.github/workflows/supabase-migrate.yml`،
`workflow_dispatch` بس، بياخد اسم الملف + تأكيد بنفس الاسم، وبيرفض يشتغل
لو `SUPABASE_DB_URL` مش موجود. الـ URL مش بيطلع في الـ log.
`psql -v ON_ERROR_STOP=1`، وأول خطأ بيوقف الملف.

**التحقق بعد التطبيق** مكتوب آخر ملف الـ SQL نفسه (خمس استعلامات: مفيش
`anon`، الصف الافتراضي، صلاحيات الدالتين، الـ realtime، ورقم النسخة بيزيد).

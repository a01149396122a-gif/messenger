# قاعدة البيانات — ملفات الترحيل (migrations)

الترتيب اللي بيتبني بيه المشروع من الصفر. شغّل كل ملف مرة واحدة، بالترتيب:

```
00_private_schema.sql          schema private + private.push_config
schema.sql                     الجداول + RLS + الدوال + view chat_list + تريجر البث
patch_001_security.sql         rate limit + حراس التعديل + دوال + تريجر الإشعارات
patch_002_hardening.sql        حظر + أعمدة غير قابلة للتغيير + RLS للريل تايم
patch_003_features.sql         view chat_list + mark_read + app_config + باكت التخزين
patch_004_guards.sql           حراس الإدخال (المرسل، seq، العضوية)
patch_005_attachments.sql      حدود الملفات + نوع file
patch_006_revision.sql         عمود revision + السيكوينس + التريجر + الفهرس
patch_007_typing_voice.sql     سياسة بث typing + نوع voice
patch_008_invites.sql          الدعوات + allowed_users + claim_username
patch_009_mute_pin.sql         الكتم والتثبيت + my_chat_flags
patch_010_invite_fixes.sql     تصحيحات الدعوات واسم المستخدم
patch_011_contacts.sql         بصمة الرقم + match_contacts
patch_012_contacts_cap_order.sql  ترتيب ثابت قبل القص في match_contacts
patch_013_clear_and_star.sql   المسح عندي + المحفوظات
patch_014_revision_seq_grant.sql  grant على messages_revision_seq
patch_015_reactions.sql        message_reactions + toggle_reaction + النشر للريل تايم
patch_016_signup_errors.sql    handle_new_user بأخطاء عربية + username_available
```

## ملاحظة مهمة: الملفات دي بأثر رجعي (retroactive)

الملفات من `patch_006` وطالع **اتطبقت على قاعدة البيانات الحية قبل ما تتضاف للمستودع**.
النص اللي جوه كل ملف هو النص اللي اتشغّل فعلاً في الإنتاج، مش نسخة منظّمة بعده.
يعني:

- الترتيب فوق هو الترتيب اللي اتطبّق بيه، ومفيش ملف اتشغّل مرتين بشكل متعارض.
- `patch_006` و `patch_007` كان لهم نسخة أولى في المستودع مكتوبة قبل التطبيق؛
  النسخة اللي هنا هي اللي اتشغّلت، فحلّت محل القديمة.
- `patch_014` مش تحسين اختياري: من غيره كل إدخال رسالة بيفشل بـ
  `42501 permission denied for sequence messages_revision_seq`، لأن
  `patch_006` حطّ default على العمود بس ما دّاش صلاحية `usage` للـ sequence.
- `patch_015` بيعرّف `message_reactions` — العميل بيعتمد عليه من نسخة 0.3.7.

من هنا ورايح: أي تغيير في السكيما يتكتب كملف مرقّم جديد في المستودع **قبل** ما يتشغّل،
والملف اللي بيتشغّل هو اللي بيتكوميت زي ما هو.

## اختبار الصلاحيات

`test_rls.sql` سكربت يدوي: بياخد 3 أرقام مستخدمين من Authentication → Users،
وبيختبر 11 حالة (غريب، قارئ، انتحال، آخر مالك…) وبيرجّع كل حاجة زي ما كانت.
بيتقرأ آخر الملف عشان تعرف معنى كل سطر ناتج.

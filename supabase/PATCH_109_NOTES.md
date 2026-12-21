# patch_109 — دعم التلاتة اللي جيمناي طلبهم

الملفات:
- `supabase/patch_109_presence_and_list_flags.sql` — الباتش (إضافي بالكامل).
- `lib/data/chat_presence_channel.dart` — وحدة العميل لقناة الحضور.
- `supabase/patch_109_presence_and_list_flags_ROLLBACK.sql` — إرجاع كامل.
- `tools/test_patch_109.py` — اختبار على PostgreSQL مؤقت (مش الإنتاج)، بيختبر الباتش والـ rollback.

الحالة باختصار: (١) حضور حقيقي **جديد**، (٢) تثبيت المحادثة **موجود ومطبّق حي** والباتش بيزوّد قراءة وترتيب، (٣) عدّاد غير المقروء **موجود ومطبّق حي** والباتش بيحدّد «آخر رسالة مقروءة» بدقة.

## ١) «متصل الآن»

الموجود حاليًا: `profiles.last_seen_at` بيتحدث بنبضة `touch_last_seen` كل ٢٠ ثانية من التطبيق، و`chat_presence()` بترجّع «متصل» لو آخر ظهور أقل من دقيقتين، وشاشة الشات بتسأل الدالة كل ٣٠ ثانية. يعني كتابة مستمرة + سؤال دوري.

الجديد: قناة Realtime Presence خاصة لكل محادثة، topic = `presence:<chat uuid>`:

- `realtime_topic_presence()` بتقرا الموضوع وترجّع uuid أو null (نفس نمط `realtime_topic_chat`).
- سياستين على `realtime.messages`: `select` (يستقبل حضور) و`insert` (ينشر حضوره)، الاتنين للأعضاء بس عبر `is_chat_member`.
- العميل: `ChatPresenceChannel` بيشترك، بيعمل `track({'user_id', 'at'})` مرة عند الاشتراك وكل مرة الاتصال يرجع، وبيقرا `presenceState()` في `onPresenceSync`.
- مفيش كتابة على الداتابيز ومفيش مؤقت في كود التطبيق: سيرفر الريل تايم هو اللي بيعمل النبضة.
- `last_seen` و`chat_presence` ما اتلمسوش: هما الـ fallback لو القناة وقعت أو الطرف التاني على نسخة قديمة.

عقد العميل: القناة `presence:<chat_id>`، `private: true`، المفتاح = `user_id` (جهازين لنفس المستخدم = حالة واحدة)، الحمولة `{user_id, at}`.

## ٢) تثبيت المحادثات

الموجود حاليًا (مطبّق حي، متأكد بالقراءة من القاعدة): `chat_members.pinned_at` + `set_chat_pin(uuid, boolean)` + `my_chat_flags()` بترجّع pinned_at/muted_until/wallpaper/archived_at، والقائمة بتفرز المثبت الأول على العميل. بيشتغل للفردية والجروبات لأنه على صف العضوية (كل واحد بيستخدم التثبيت بتاعه).

الجديد في الباتش:

- فهرس `chat_members_user_pinned_idx (user_id, pinned_at desc nulls last)`.
- `chat_list` بقى فيه `pinned_at` و`muted_until` و`archived_at` في نفس قراءة القائمة، فالترتيب يبقى استعلام واحد:

```dart
await supabase.from('chat_list')
  .select()
  .order('pinned_at', ascending: false, nullsFirst: false)
  .order('last_message_at', ascending: false);
```

## ٣) عدّاد الرسائل غير المقروءة

الموجود حاليًا: `chat_list.unread_count = greatest(seq - last_read_seq, 0)`، و`my_last_read_seq`، و`mark_read(chat, seq)` اللي بيرفع الرقم ومابيرجعش لورا أبدًا (وبيسقّفه بسقف المحادثة). العميل بيستخدمه في بادج القائمة وفي فاصل «رسايل جديدة» (فيه اختبار `test/unread_divider_test.dart`).

الجديد في الباتش (أعمدة زيادة، والقديم زي ما هو):

- `my_read_anchor_seq` — آخر رسالة مقروءة فعليًا (أو آخر رقم اتمسح). دي اللي العميل يبني عليها الفاصل.
- `first_unread_seq` — أول رسالة جديدة (anchor + 1)، صفر لو مفيش جديد.
- `unread_after_clear` — عدّاد واعي بـ«مسح المحادثة»: بعد المسح بيرجع صفر حتى لو `last_read_seq` لسه ورا.

`unread_count` القديم ما اتغيّرش معناه، عشان أي نسخة قديمة بتقراه تفضل شغالة.

## مطبّق حي — ٢١‎/١٢‎/٢٠٢٦

اتطبّق على قاعدة الإنتاج (mgfjceiordojeptwtspy) كترانزاكشن واحدة، والـ SQL Editor رد «Success. No rows returned».

| القياس | قبل | بعد |
| --- | --- | --- |
| أعمدة chat_list | ١٥ | ٢١ |
| سياسات realtime.messages | ٥ | ٧ |
| دالة realtime_topic_presence | ٠ | ١ |
| فهرس chat_members_user_pinned_idx | — | ١٦ ك.ب |
| chat_members / chats / messages | ٦٦ / ٣٤ / ١٥٨٢ | ٦٦ / ٣٤ / ١٥٨٢ |

مفيش صف اتلمس ومفيش داتا اتغيرت. التحقق بعد التطبيق على بيانات حقيقية: webtest2121 بيشوف ٥ محادثات من ٣٤ (RLS شغالة) والأعمدة القديمة الـ١٥ لسه بتتقرأ بنفس الأسماء، وصف webtest2 في محادثة فيها جديد رجّع `unread_count=٢١` و`my_read_anchor_seq=٥` و`first_unread_seq=٦` و`unread_after_clear=٢١`.

## اللي محتاج انتباه
- `create or replace view` بيسمح بزيادة أعمدة في الآخر بس، فالنص جوه الباتش هو نص الـ view الحيّ بالحرف + الأعمدة الجديدة. الاختبار بيتأكد إن ترتيب الأعمدة القديمة ما اتغيّرش.
- وحدة Dart ما اتبنتش هنا (مفيش Flutter SDK في بيئة الشغل). الـ API المستخدم موجود في `realtime_client` (onPresenceSync / presenceState / track / untrack / removeChannel) وفي `SupabaseClient.removeChannel` المستخدم أصلًا في المستودع.
- التراجع: `patch_109_..._ROLLBACK.sql` بيشيل السياستين والدالة والفهرس ويرجّع `chat_list` لنصه القديم (drop + create لأن `create or replace view` مش بيشيل عمود). الاختبار بيتأكد إن التراجع بيرجّع كل حاجة وإن القائمة بتفضل شغالة.
- نبضة `touch_last_seen` ما اتشالتش: دالة push بتعتمد عليها عشان ما تبعتش إشعار لمستخدم قاعد قدام الشاشة. لو الحضور اللحظي اتعمم على القائمة، ساعتها ينفع نخفف النبضة — قرار منفصل.

## التحقق

```bash
pip install pgserver psycopg2-binary   # مرة واحدة
python3 tools/test_patch_109.py        # → patch_109 contract passed.
```

الاختبار بيبني سكيما مطابقة للأعمدة الحيّة، بيطبّق الباتش، وبيتأكد من: موضوع الحضور (presence:<uuid> بس)، السياستين، ترتيب المثبت، anchor وfirst_unread_seq، عدّاد بعد المسح، إن غير العضو مش شايف صفوف، وإن أعمدة `chat_list` القديمة في نفس ترتيبها.

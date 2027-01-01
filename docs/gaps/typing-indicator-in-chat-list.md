# فجوة: «يكتب…» في قائمة المحادثات

**الحالة:** ناقص عن قصد. القايمة **مش** بتعرض «يكتب…»؛ بتعرض آخر رسالة.
**السبب:** الإشارة الحالية متاحة على قناة كل محادثة لوحدها، والقايمة محتاجة
إشارة على مستوى المستخدم.
**تاريخ التسجيل:** ٢٤ ديسمبر ٢٠٢٦ (مرجع الشكل ٣٤١٥٣٧، بند ٦).
**قرار:** مفيش تغيير سيرفر دلوقتي (المستخدم لسه عليه patch SQL واحد
متطبّقش). الملف ده جاهز للتنفيذ لما يتقرر.

## اللي موجود دلوقتي (بأرقام)

- `send_typing(p_chat)` في `supabase/patch_040_send_typing.sql:13` بتبعت
  `realtime.send(..., 'typing', 'chat:' || p_chat::text, true)` — **قناة
  المحادثة بس**.
- التطبيق بيسمعها في `lib/data/supabase_chat_repository.dart:1270`
  (`.onBroadcast(event: 'typing')` جوه `openChannel()`).
- `openChannel()` بيفتح قناة `chat:<chatId>` لما **شاشة المحادثة** تشترك،
  وبتتقفل معاها.
- `TypingService.watch(chatId)` (`lib/data/typing_service.dart:40`) بتشتغل
  على محادثة واحدة في المرة وبتفكّ الاشتراك السابق.

## ليه القايمة مش بتستخدمه

عشان القايمة تعرض «يكتب…» للمحادثات الظاهرة، لازم تشترك في `chat:<id>` لكل
صف. التكلفة:

- **قناة realtime لكل محادثة ظاهرة** — قايمة فيها ٢٠ محادثة = ٢٠ قناة
  متزامنة. ده مش استخدام مقصود للمنصة (حدود الاشتراكات + بطارية + شبكة).
- **تكرار التسليم**: `typing_service.dart` موثّق فيه إن فتح قناة تانية بنفس
  الـtopic بيخلّي كل حدث يتسلّم مرتين.
- **تعارض مع الشات المفتوح**: شاشة المحادثة بتفتح نفس القناة، وفيها منطق
  «القناة القديمة ميتة» (`_channelStatus`) — اشتراك القايمة ممكن يلخبطه.

يعني الحل ده بيضيّق على المستخدم عشان زينة بصرية. مرفوض.

## الحل الصح — رخيص جدًا، والبنية التحتية موجودة

**مش محتاج اشتراك جديد في التطبيق خالص.** الجهاز مشترك أصلاً في قناة
`user:<uid>`: `lib/data/user_realtime.dart:123` (`private: true`)، وبيسمع
عليها `message_changed` و`call_changed` و`delivery_receipt` و`read_receipt`.
والسيرفر أصلاً بيبعت على نفس الـtopic ده في
`supabase/patch_032_user_channel_broadcast.sql:64` و`:113`، وسياسة الاشتراك
متعرّفة في `:143`.

### التغيير المطلوب (SQL فقط + سطرين في التطبيق)

```sql
-- نفس دالة patch_040 + بث إضافي على قناة كل عضو تاني
create or replace function public.send_typing(p_chat uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_member uuid;
begin
  if v_uid is null then return; end if;

  if not exists (
    select 1 from public.chat_members cm
     where cm.chat_id = p_chat and cm.user_id = v_uid
  ) then
    return;
  end if;

  begin
    -- زي ما هي: قناة المحادثة (الشات المفتوح)
    perform realtime.send(
      jsonb_build_object('user_id', v_uid, 'chat_id', p_chat, 'at', now()),
      'typing', 'chat:' || p_chat::text, true
    );

    -- جديد: قناة كل عضو تاني (القايمة)
    for v_member in
      select cm.user_id from public.chat_members cm
       where cm.chat_id = p_chat and cm.user_id <> v_uid
    loop
      perform realtime.send(
        jsonb_build_object('user_id', v_uid, 'chat_id', p_chat, 'at', now()),
        'typing', 'user:' || v_member::text, true
      );
    end loop;
  exception when others then
    null; -- المؤشر مش حرج
  end;
end;
$$;
```

### التغيير في التطبيق (بعد تطبيق الـSQL)

1. `UserRealtime`: إضافة `typing` للـ`StreamController` الموجود، و
   `.onBroadcast(event: 'typing', ...)` على القناة اللي بتتفتح أصلاً في
   `user_realtime.dart:123`. **صفر اشتراكات زيادة.**
2. `ChatListScreen`: تسمع الستريم، تحتفظ بخريطة `chatId → آخر وقت`، والصف
   يعرض «يكتب…» بلون أخضر لو الفرق أقل من ~٤ ثواني.
3. مؤقت واحد (مش مؤقت لكل صف) بينضّف الخريطة.

**التكلفة النهائية:** حدث broadcast صغير كل ~٣ ثواني لكل محادثة بيكتب فيها
الطرف التاني، على اشتراك موجود بالفعل.

## لحد ما يتنفّذ

- القايمة بتعرض آخر رسالة زي ما هي — مفيش «يكتب…» كاذبة ولا مؤشر وهمي.
- الشات المفتوح بيعرض «يكتب…» عادي؛ الفجوة في القايمة بس.
- مفيش زرار ولا صف بيدّعي إن الميزة موجودة.

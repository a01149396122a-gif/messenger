# ريليه الإشعارات

خدمة Node صغيرة على سيرفرك: الداتابيز بتناديها لما رسالة تتخزن، وهي بتبعت
إشعار FCM لباقي أعضاء المحادثة.

**ليه هنا مش على Supabase؟** مفيش حد لحجم الاستخدام، والمفاتيح الحسّاسة
(`service_role` و Firebase) بتفضل على سيرفرك — مش في التطبيق ولا في وظيفة سحابية.

## المطلوب

- Node 18 أو أحدث.
- ملف **service account** من Firebase Console → Project settings →
  Service accounts → Generate new private key.
- سيرفرك الصغير (2 vCPU / 4 GB) شغال عليه البوت — الخدمة دي بتاخد حوالي
  60–80 ميجا رام، فخد بالك من المساحة الفاضية.

## التشغيل

```bash
cd relay
cp .env.example .env      # واملا القيم
npm install
node server.js
```

اختبار سريع:

```bash
curl -s localhost:8080/health
# {"ok":true}
```

## ربطه بالداتابيز

في `supabase/push_webhook.sql` عدّل السطرين دول وشغّل الملف:

```sql
insert into private.push_config (id, url, secret)
values (
  true,
  'https://YOUR_SERVER/push',
  'نفس-قيمة-PUSH_WEBHOOK_SECRET'
)
on conflict (id) do update set url = excluded.url, secret = excluded.secret;
```

> لو السيرفر مش على HTTPS، خلي البورت مقفول على الـ firewall ومفتوح
> لـ Supabase بس. الأفضل تحط الريليه ورا Caddy/Nginx بـ HTTPS.

## تشغيل دائم (systemd)

```ini
# /etc/systemd/system/push-relay.service
[Unit]
Description=Messenger push relay
After=network.target

[Service]
WorkingDirectory=/opt/push-relay
ExecStart=/usr/bin/node server.js
Restart=always
RestartSec=5
EnvironmentFile=/opt/push-relay/.env
User=www-data

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl enable --now push-relay
sudo journalctl -u push-relay -f
```

## السلوك

- بيرفض أي طلب من غير `x-webhook-secret` مطابق (مقارنة ثابتة الزمن).
- بيقرأ الرسالة من الداتابيز بنفسه — مش بيثق في الـ payload.
- بيستثني الكاتب.
- **بيستثني اللي كان نشط في آخر 30 ثانية** (`profiles.last_seen_at`).
- بيمنع تكرار نفس الرسالة لو الـ webhook اتنادى مرتين.
- بيمسح التوكنات الميتة من `device_tokens`.
- **الإشعار data-only**: مفيش نص رسالة ولا عنوان في الـ payload، فمفيش حاجة
  بتظهر على شاشة القفل. اللي بيتبعت: `chat_id` و`sender_id` و`seq` بس،
  والتطبيق هو اللي هيقرر يعرض إيه (لما نضيف معالج الإشعارات).
- **حد 5 إشعارات** لنفس المستخدم من نفس المحادثة في الدقيقة
  (`MAX_PER_CHAT_PER_MINUTE`)، عشان مجموعة كبيرة ما تغرقش حد.
  العدّ في الذاكرة، فبيتصفّر لو الخدمة عملت restart.

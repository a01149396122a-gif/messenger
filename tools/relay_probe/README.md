# relay_probe — فحص مسار السيرفر الوسيط

سكربت Node بيفتح Chrome حقيقي ويعمل اتصال WebRTC بين طرفين
بـ`iceTransportPolicy: relay`، وبعدها بيطبع:

- نوع الـcandidate-pair اللي الاتصال اختاره (لازم `relay`)
- وقت الاتصال بالمللي ثانية
- الـRTT والبایتات المتغيرة على المسار

## التشغيل

```bash
npm i puppeteer-core
ICE_JSON='[{"urls":"turns:HOST:443?transport=tcp","username":"U","credential":"P"}]' \
  node tools/relay_probe/probe.js
```

من غير `ICE_JSON` بيستخدم openrelay العام (بيانات دخول مشتركة معلنة، مش سر).
النتيجة المتوقعة على مسار سليم: `RESULT: relay path OK` ونوع المسار `relay`.

## نتيجة التشغيل 2026-12-21 (من سيرفر بيانات، مش موبايل مصري)

openrelay العام (اللي التطبيق بيستخدمه كاحتياطي مكتوب في الكود) **مش بيدي
أي candidate من نوع relay**: الاتصال بيفضل `timeout` والـcandidates فاضية،
مرتين، على TCP وTLS على ٤٤٣. يعني لو نداء `ice-servers` فشل عند مستخدم،
مفيش سيرفر وسيط شغال خالص عنده، والمكالمة على بيانات الموبايل هتفشل.

ده مش إثبات على Metered نفسه: مسار Metered بيتقاس بنفس السكربت ببيانات
الدخول المؤقتة بتاعته.

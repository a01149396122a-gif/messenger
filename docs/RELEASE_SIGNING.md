# توقيع الإصدار

كل APK بيتوزّع للناس لازم يكون موقّع بمفتاح الإصدار الرسمي. البوابة في
`android/app/build.gradle.kts` بتوقف البناء لو الشرط ده مش متحقق.

## البصمة الرسمية

SHA-256 للشهادة:

```
55:84:66:A4:EC:E5:EE:DB:51:3A:51:3A:04:E1:C7:83:95:34:15:70:59:54:44:B8:63:B2:FD:FC:E7:7C:E9:7F
```

البوابة بتقارن بصمة الـkeystore بالبصمة دي وبتفشل لو مش مطابقة. البصمة
متحققة من APK 183 و184.

## إزاي البوابة بتشتغل

- **الملف `android/key.properties` مش موجود** → البناء بيفشل، إلا لو البناء
  للمحاكي (`--target-platform android-x64` بس) أو فيه `-PallowDebugSigning=true`.
- **الملف موجود بس الـkeystore مش على مساره** → البناء بيفشل.
- **الـkeystore موجود بس البصمة مختلفة** → البناء بيفشل.

الاستثناء الوحيد لبناء المحاكي سببه إن x86_64 مش بيتوزّع على تليفون، فمفيش
خطر إن حد يستقبله.

## على CI

الـsecrets المطلوبة في الريبو:

| Secret | إيه فيه |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | الـ`.jks` متحوّل بـ`base64 -w0` |
| `ANDROID_STORE_PASSWORD` | باسورد الـkeystore |
| `ANDROID_KEY_PASSWORD` | باسورد المفتاح (اختياري، بيرجع لباسورد الـkeystore) |
| `ANDROID_KEY_ALIAS` | اسم المفتاح (افتراضيًا `upload`) |

لو `ANDROID_KEYSTORE_BASE64` فاضي، الـworkflow مش بيكتب `key.properties`،
والبوابة بتوقف البناء برسالة واضحة بدل ما تطلع APK موقّع بالديبج.

## محليًا

اعمل `android/key.properties`:

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=upload-keystore.jks
```

المسار في `storeFile` نسبي لمجلد `android/app`.

للشغل على المحاكي من غير مفتاح:

```bash
flutter build apk --release --target-platform android-x64
```

أو، لو محتاج بناء release على جهاز حقيقي بمفتاح الديبج لأي سبب مؤقت:

```bash
flutter build apk --release -PallowDebugSigning=true
```

الـ`-PallowDebugSigning=true` **ممنوع** في أي بناء بيتوزّع.

## التأكد من APK جاهز

```bash
keytool -printcert -jarfile app-release.apk | grep SHA256
```

لازم تطلع البصمة اللي فوق.

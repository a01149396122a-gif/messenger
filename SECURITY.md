# الأمان — مفاتيح توقيع الإصدارات

## المفتاح المحروق: `892d0aed…`

`89:2D:0A:ED:50:61:1F:01:A4:BE:B5:DC:62:07:C6:82:89:6C:C0:B5:D1:46:58:F5:2E:CB:D0:9B:3F:68:E2:AC`

(`CN=Messenger, OU=Mobile, O=Messenger, L=Cairo, C=EG`)

المفتاح الخاص بيه وباسورداته (`android/app/upload-keystore.jks` و
`android/key.properties`) كانوا مرفوعين في المستودع ده من 21 ديسمبر 2026
(كوميت `c3ae35d4`). أي حد عنده وصول للريبو أو لنسخة منه يقدر يوقّع APK
أندرويد يتقبل عند المستخدمين كتحديث شرعي.

- **متحطش توقيع بالمفتاح ده تاني.**
- الملفين اتشالوا من `main` في `88ad0f80` وموجودين في `.gitignore`، بس لسه
  في تاريخ git، فالمفتاح يفضل محروق. متحاولش "تنضّف" الملف ده من غير ما
  تعرف إن التاريخ لسه فيه نسخة.

## المفتاح الساري: `558466a4…`

`55:84:66:A4:EC:E5:EE:DB:51:3A:51:3A:04:E1:C7:83:95:34:15:70:59:54:44:B8:63:B2:FD:FC:E7:7C:E9:7F`

(`CN=Abdullah Khaled, OU=Messenger, O=Abdullah, L=Cairo, C=EG`)

بيوصل للـCI عن طريق الـsecrets: `ANDROID_KEYSTORE_BASE64`، `ANDROID_KEY_ALIAS`،
`ANDROID_STORE_PASSWORD`، `ANDROID_KEY_PASSWORD`. كل الإصدارات من build 182
موقّعة بيه.

## اللي بيترتب على ده

- builds 175–181 موقّعة بالمفتاح المحروق، و182+ بالمفتاح الساري. أندرويد بيرفض
  تثبيت APK مفتاحه مختلف عن المثبَّت، فـ**أي مستخدم على build 181 أو أقل لازم
  يمسح التطبيق مرة واحدة** قبل ما يثبّت نسخة حديثة.
- تدوير المفتاح الساري تاني معناه نفس الحاجة لكل المستخدمين (مسح إجباري)،
  فخليه آخر حل.
- خطوات أطول لتنضيف تاريخ git من الملفين موجودة في `SECURITY.md` على فرع
  `integration/next`.

---

# إزالة الملفين من تاريخ git

## إزالة نظيفة من التاريخ — اللي بتشتمل عليه

ما اتعملش هنا (قرار منفصل، لأن إعادة كتابة التاريخ بتأثر على كل نسخة عند
أي حد). لو اتقرر، الترتيب الصح:

### ١) اعتبر المفتاح مكشوف — بدّله قبل أي حاجة

إعادة كتابة التاريخ **مابتصلحش** المفتاح اللي اتسرب: أي حد نزّله قبل كده
معه نسخة. فالأولوية:

- لو التطبيق **لسه ما اتنشرش** على Google Play: اعمل keystore جديد
  (`keytool -genkeypair`)، وباسوردات جديدة، وحدّث الـ secrets على GitHub.
- لو **اتنشر** بمفتاح Play App Signing: مفتاح التوقيع الحقيقي عند جوجل،
  واللي في الريبو هو *upload key* — تقدر تطلب من Play Console استبداله
  (App integrity → Upload key certificate → Request upload key reset)،
  وبعدها تعمل upload key جديد.
- بدّل أي باسورد/توكن تاني كان جوه `key.properties` أو اتسرب معاه.

### ٢) أعد كتابة التاريخ بـ git-filter-repo

`git filter-branch` بطيء ومش موصى بيه. استخدم
[git-filter-repo](https://github.com/newren/git-filter-repo):

```bash
# على نسخة مرآة كاملة (كل الفروع والتيجات)
git clone --mirror https://github.com/<owner>/<repo>.git repo.git
cd repo.git
git filter-repo --invert-paths \
  --path android/app/upload-keystore.jks \
  --path android/key.properties
git push --force --all
git push --force --tags
```

- ده بيغيّر **كل** الـ commit hashes من أول كوميت فيه الملف. أي branch أو
  tag أو PR قديم بيبقى مفصول.
- كل واحد عنده clone لازم يعمل clone جديد (مش pull).
- الـ forks على GitHub بتحتفظ بتاريخها القديم: لازم تتشال أو تتحدّث،
  وإلا النسخة المسربة تفضل موجودة فيها.

### ٣) خلّي GitHub يمسح الكوميتات اللي بقت غير قابلة للوصول

بعد الـ force push، الكوميتات القديمة بتفضل قابلة للوصول على GitHub لحد ما
هو ينضّفها (وممكن تفضل ظاهرة من روابط مباشرة أو في الكاش):

- افتح تذكرة لـ GitHub Support: *"Please remove cached views and unreachable
  objects containing a leaked Android keystore in <repo>"*، وابعت أسماء
  الملفات والـ commit hashes القديمة.
- الطريقة الأضمن: **امسح الريبو وأعد إنشاءه** وارفع التاريخ المنضّف — بتمسح
  الكاش والـ forks والـ PR refs مع بعض. الثمن: بتروح الـ issues والـ stars
  وإعدادات الريبو.

### ٤) تحقق بعد التنضيف

```bash
git log --all --oneline -- android/key.properties      # لازم يطلع فاضي
git rev-list --all | xargs -L1 git ls-tree -r --name-only | grep -i keystore   # فاضي
git log --all --oneline -- android/app/upload-keystore.jks                     # فاضي
```

وكمان: بحث الكود على GitHub عن اسم الملف، وقايمة الـ forks، وأي Actions
artifacts قديمة فيها الـ APK الموقّع (مش خطر بحد ذاته، بس بيفضل مربوط
بالمفتاح القديم).

### ٥) امتى ما تعملش ده

لو الريبو **خاص** ومحدود الوصول (الحالة هنا: `private`)، الخطر بيقل بكتير،
والأولوية تبقى لتبديل المفتاح والباسوردات بدل إعادة كتابة التاريخ. إعادة
الكتابة بتكسر كل الـ clones والـ branches المفتوحة، فبتتعمل لما يكون التسريب
عام أو لما الـ upload key نفسه يبقى محتاج يتغير.

## قواعد دايمة

- أي ملف فيه سر (keystore، `key.properties`، `google-services.json`،
  `.env`، service account) ما يتضافش للريبو من الأول.
- الأسرار في GitHub Secrets أو في لوحة Supabase، مش في الملفات.
- `git status` قبل أي `git add -A` — وخصوصًا `git add .` في مشروع فيه
  ملفات إعداد محلية.

# الأمان — مفاتيح التوقيع في تاريخ git

## اللي حصل

`android/app/upload-keystore.jks` (مفتاح توقيع الإصدار) و`android/key.properties`
(فيه `storePassword` و`keyPassword` و`keyAlias` و`storeFile`) كانوا **متتبَّعين
في git**، يعني موجودين في تاريخ المستودع، ومتاحين لأي حد عنده وصول للريبو
(أو نسخة/فورك منه).

`.gitignore` كان فيه السطرين دول من الأول، بس الملفين اتضافوا قبل كده،
و`.gitignore` مابيشيلش حاجة متتبَّعة بالفعل.

## اللي اتعمل في الباتش ده

- `git rm --cached` للملفين: بقوا مش متتبَّعين، وأي كوميت جديد مابيشيلهمش.
- `.gitignore` زي ما هو (السطرين موجودين).
- الـ workflows بتكتب الملفين من secrets (`ANDROID_KEYSTORE_BASE64`،
  `ANDROID_STORE_PASSWORD`، `ANDROID_KEY_PASSWORD`)، فمفيش حاجة بتعتمد
  على وجودهم في الريبو.

**مهم:** ده بيمنع التسريب في الكوميتات الجديدة بس. **الملفين لسه موجودين في
التاريخ**، وأي حد يعمل clone يقدر يطلعهم بـ:

```bash
git log --all --oneline -- android/key.properties
git show <commit>:android/key.properties
```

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

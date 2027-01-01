# patch_191 — ملاحظات التنفيذ (٢٠٢٧-٠١-٠١)

فحص أمان كامل لقاعدة `mgfjceiordojeptwtspy` اتقرا من اللايف (٥٣ جدول، ٨٥ policy،
٤ buckets، ١٨٩ دالة SECURITY DEFINER). اللي اتغيّر فعلاً:

## ١. `patch_191_security_hardening.sql` — اتطبّق على القاعدة اللايف
- `business_profiles` insert/update/delete: الدور بقى `authenticated` بدل `public`.
- دالة جديدة `can_see_profile_field_for(p_viewer, p_owner, p_field)` — نسخة من
  `can_see_profile_field` بتاخد المشاهد كوسيط، عشان تتنادى من edge function
  شغالة بـservice_role (`auth.uid()` جوّاها null). نفس سبب وجود `can_see_status_for`.
  اتأكدنا: self = true، null = false، anon مش قادر ينفّذها، وsearch_path = ''.

## ٢. `functions/gif-proxy` — هنا + منشورة لايف
الدالة كانت من غير أي تحقق من المستخدم: الـanon key (عام في التطبيق والويب) بيعدّي
فحص الـJWT القديم، فأي حد كان يقدر يستنزف مفتاح Giphy (حد ١٠٠ طلب/ساعة).
اتضاف `getUser` + `is_allowed` قبل أي رد. العميل (`Supabase.functions.invoke`)
بيبعت توكن المستخدم تلقائيًا، فمفيش تغيير مطلوب في التطبيق.

## ٣. `functions/media-read-url` — الملف هنا **مطابق للنسخة اللايف** (٢٦٦٢٩ حرف)
النسخة اللايف = نسخة وضع الدفعة (`serveBatch` + `media_read_batch`) اللي كانت
اتنشرت قبل كده، **+** باتش خصوصية صورة البروفايل، **+** إصلاحين أمان:
`row.allowed !== true` (fail-closed في فحص الحساب المفعّل بدل `=== false`) وسقف
٦٤ كيلوبايت على جسم الطلب قبل تحليله. الملف في الفرع هو اللايف بالظبط.

⚠️ `media_read_batch` نفسها (RPC) **مش موجودة في الريبو** — هي شغل الأداء واتعملت
على القاعدة اللايف بس. لازم تتضاف كـpatch قبل أي بناء من الصفر.

باتش خصوصية الصورة اتضاف في ٣ أماكن:

1. جوه `serveBatch`، قبل `const resolved = await Promise.all(...)`:

```ts
const avatarOwners = [...new Set(items.filter((i) => i.kind === "avatar" && i.ownerId && i.ownerId !== uid).map((i) => i.ownerId))];
const avatarAllowed = new Map<string, boolean>();
await Promise.all(avatarOwners.map(async (owner) => {
  const { data: canSee, error: seeErr } = await admin.rpc("can_see_profile_field_for", {
    p_viewer: uid, p_owner: owner, p_field: "profile_photo",
  });
  if (seeErr) { avatarAllowed.set(owner, false); return; }
  avatarAllowed.set(owner, canSee === true);
}));
```

2. جوه لوب `serveBatch`، بعد بلوك `item.kind === "status"`:

```ts
if (item.kind === "avatar" && item.ownerId !== uid && avatarAllowed.get(item.ownerId) !== true) {
  return { path: item.path, error: "not_allowed" };
}
```

3. المسار الفردي، بعد بلوك `kind === "chat"`:

```ts
if (kind === "avatar" && uid !== ownerId) {
  const { data: canSee, error: seeErr } = await admin.rpc("can_see_profile_field_for", {
    p_viewer: uid, p_owner: ownerId, p_field: "profile_photo",
  });
  if (seeErr) return json({ error: "not_allowed" }, 403);
  if (canSee !== true) return json({ error: "not_allowed" }, 403);
}
```

السبب: مسار `avatar/<uid>/<file>` كان بيتأكد من التوكن + `is_allowed` بس، من غير
فحص `profile_photo` — يعني صورة بروفايل صاحبها مخبّيها كانت لسه بتتقرا لو حد معاه
المسار (نفس نوع تسريب الحالة).

⚠️ **النسخة اللايف هي المصدر لـ`media-read-url`.** أي تعديل عليها يبدأ من اللايف،
لأن الفرع اتأخر عنها قبل كده. اتأكد من طول الملف اللايف (٢٣٨٣١) بعد أي نشر.

## قرارات اتسابت زي ما هي (بعد فحص المعتمدين)
- **`is_allowed` متغيّرتش:** `can_see_status_for` و`media_read_batch` بينادوها
  بمستخدم صريح من `service_role` (auth.uid() = null) — شرط `p_user = auth.uid()`
  كان هيقفل صور الحالات وكل الميديا.
- `profiles_select`: البحث بالـusername محتاجها.
- `username_available` من anon: شاشة التسجيل بتناديها قبل إنشاء الحساب؛ سحبها
  مش بيكسر التسجيل (الكود بيكمّل لو رجعت null) بس بيشيل الفحص المبكر.
- `account_can_send` (coalesce true): مفيش مستخدم من غير profile (٠)، ومفيش مسار
  بيحذف صف profile.
- `app_config` / `app_remote_config` / `user_badges` مقروءة لكل authenticated: مفيها أسرار.
- `preview-site` bucket عام: بناء الويب بس (٢١٦ ملف)، مفيش ميديا شات.
- `client_error_logs` (user_id NULL).
- **لسه مفتوح:** `profiles.avatar_url` ممنوح SELECT لأي authenticated و`profiles_select`
  بتسمح بقراءة أي صف — يعني **مسار** الصورة لسه بيتقرا من الجدول حتى لو الصورة
  مخبّية. اللي اتقفل هو قراءة الملف نفسه. تضييقه بيمس شاشة البحث، فمحتاج قرار.

## ٤. media-read-url — وضع «ناقص» بدل 546 (بعد لوجات ٠١:٣٨:٥٢)
`media_read_batch` بتاخد statement timeout على الدفعات الكبيرة (اتقاس ٣٢.٦ث على
n=8) والـworker بيتم قتله قبل ما يرجع أي رد → العميل بيشوف 546 ومفيش استجابة
خالص. اللي اتعمل:

- الدفعة بتتقسم لنداءات كل واحد ٦ مسارات (`BATCH_RPC_CHUNK`).
- كل نداء تحت سقف زمني ٤ ثواني (`raceTimeout`) — لو عدّى، المسارات دي بتمشي على
  المسار القديم (media_slot_for + فحص العضوية) بدل ما الفنكشن تعلّق.
- أي فشل/تأخير بيرفع علم `degraded` والرد بيرجع **200** مع النتايج اللي قدرت
  تتحل: `{ results: [...], degraded: true }`.
- `serveBatch` ملفوفة في try/catch: أي انفجار غير متوقع بيرجع 200 بالمسارات
  و`error: "degraded"` بدل ما الـworker يموت.
- المؤقت بيتمسح لما الوعد يحسم (مفيش تايمرات معلّقة).

# patch_151 — ملاحظات التنفيذ (٢٠٢٧-٠١-٠١)

الفحص الكامل (٥٣ جدول، ٨٥ policy، ٤ buckets، ١٨٩ دالة SECURITY DEFINER) اتقرا من
القاعدة اللايف. التقرير الكامل في محادثة Instinct؛ اللي اتغيّر فعلاً:

## ١. `patch_151_security_hardening.sql` — اتطبّق على القاعدة
- `business_profiles` insert/update/delete: الدور بقى `authenticated` بدل `public`.
- دالة جديدة `can_see_profile_field_for(p_viewer, p_owner, p_field)` — نسخة من
  `can_see_profile_field` بتاخد المشاهد كوسيط، عشان تتنادى من edge function
  شغالة بـservice_role. اتأكدنا: self = true، null = false، وanon مش قادر ينفّذها.

## ٢. `functions/gif-proxy` — الكود هنا + اتنشر لايف
الدالة كانت من غير أي تحقق من المستخدم: الـanon key (عام في التطبيق والويب)
بيعدّي فحص الـJWT القديم، فأي حد كان يقدر يستنزف مفتاح Giphy (حد ١٠٠ طلب/ساعة).
اتضاف: `getUser` + `is_allowed` قبل أي رد. العميل (`Supabase.functions.invoke`)
بيبعت توكن المستخدم تلقائيًا، فمفيش تغيير مطلوب في التطبيق.

## ٣. `functions/media-read-url` — اتنشر لايف، **الكود هنا لسه مش محدَّث**
⚠️ النسخة اللايف من `media-read-url` (فيها وضع الدفعة `serveBatch` + `media_read_batch`)
**أحدث من اللي في الفرع**: ٢٢٦٥٧ حرف لايف مقابل ١١٢١٦ في `supabase/functions/media-read-url/index.ts`.
عشان كده الباتش اتعمل على الكود اللايف واتنشر، والفرع لازم يتزامن مع اللايف الأول.

اللي اتضاف لايف (٣ أماكن):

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
فحص `profile_photo`. يعني صورة بروفايل صاحبها مخبّيها كانت لسه بتتقرا لو حد معاه
المسار — نفس نوع تسريب الحالة.

### لسه مفتوح (مش اتغيّر، محتاج قرار)
`profiles.avatar_url` نفسه ممنوح SELECT لـ`authenticated`، و`profiles_select`
بتسمح لأي مستخدم مفعّل يقرا الصف. يعني المسار نفسه (URL) لسه بيتقرا من الجدول
حتى لو الصورة مخبّية؛ اللي اتقفل هو قراءة الملف نفسه عبر media-read-url.
تضييق ده معناه سحب grant العمود أو تضييق `profiles_select` — وده بيمس شاشة
البحث عن المستخدمين، فمحتاج قرار.

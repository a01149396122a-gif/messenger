# الأجهزة المرتبطة — v2 (تسجيل خروج حقيقي لكل جهاز)

**حالة المستند:** جاهز للتنفيذ، **مش مطبّق**. v1 الشغال دلوقتي بيعمل قايمة + «وقف
الإشعارات» + «اخرج من الأجهزة التانية». اللي ناقص في v1 هو **إبطال جلسة جهاز
واحد بالذات**، وده محتاج `service_role` — يعني edge function، مش حاجة تتطبّق من
التطبيق.

## ليه v1 مش كفاية

`device_tokens` صف توكن إشعارات. مسحه بيوقف الإشعارات فورًا، لكن **الجلسة نفسها
بتفضل مفتوحة** لحد ما الـrefresh token ينتهي. يعني «وقف الإشعارات» اسم صادق،
و«تسجيل خروج» لأ.

## اللي محتاجه v2

1. **عمود `session_id`** على `device_tokens` — الـJWT فيه claim اسمه `session_id`،
   والتطبيق بيقراه بعد الدخول ويسجّله مع التوكن.
2. **RPC `revoke_device_session(p_device_id text)`** — بتتحقق إن الصف بتاع
   المستخدم الحالي، وبترجّع `session_id` للمستخدم ده وبس (مش بتنفّذ الحذف).
3. **Edge function `revoke-device`** بـ`service_role`:
   - بتقرا الـJWT بتاع الطالب، تجيب `auth.uid()`.
   - تتأكد إن `device_tokens` فيه صف للمستخدم ده بـ`device_id` المطلوب، وتاخد
     `session_id` بتاعه.
   - `delete from auth.sessions where id = <session_id> and user_id = <uid>`.
   - تمسح صف التوكن.
   - ترجّع `{revoked: true}`.
4. **التطبيق**: الإجراء في الصف بيتحوّل من «وقف الإشعارات» لـ«تسجيل الخروج»،
   وبينادي الـfunction بدل الـRPC.

## كود مقترح (مش مطبّق)

```sql
-- 1) العمود
alter table public.device_tokens add column if not exists session_id uuid;

-- 2) الـRPC اللي بيقرا الجلسة (الحذف في الـedge function)
create or replace function public.my_device_session(p_device_id text)
returns uuid
language sql
security definer
set search_path to 'public', 'pg_temp'
as $$
  select d.session_id
    from public.device_tokens d
   where d.user_id = (select auth.uid())
     and d.device_id = p_device_id
   limit 1;
$$;
revoke all on function public.my_device_session(text) from public, anon;
grant execute on function public.my_device_session(text) to authenticated;
```

```ts
// supabase/functions/revoke-device/index.ts
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

Deno.serve(async (req) => {
  const auth = req.headers.get('Authorization') ?? '';
  // عميل المستخدم: عشان نعرف مين اللي بيطلب
  const asUser = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: auth } },
  });
  const { data: { user } } = await asUser.auth.getUser();
  if (!user) return new Response('unauthorized', { status: 401 });

  const { deviceId } = await req.json();
  if (!deviceId) return new Response('deviceId مطلوب', { status: 400 });

  // عميل الخدمة: الحذف من auth.sessions
  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { data: row } = await admin
    .from('device_tokens')
    .select('session_id')
    .eq('user_id', user.id)
    .eq('device_id', deviceId)
    .maybeSingle();

  if (!row?.session_id) return new Response('مفيش جهاز بالمعرّف ده', { status: 404 });

  await admin.from('sessions').delete().eq('id', row.session_id).eq('user_id', user.id);
  await admin.from('device_tokens').delete().eq('user_id', user.id).eq('device_id', deviceId);

  return new Response(JSON.stringify({ revoked: true }), {
    headers: { 'Content-Type': 'application/json' },
  });
});
```

## مخاطر لازم تتحسب قبل التنفيذ

- **`auth.sessions` جدول داخلي** في جوترب: اسمه وشكله ممكن يتغير مع ترقية Supabase.
  لو اتغير، الحذف بيفشل بصمت ويرجّع «تم» وهو ماعملش حاجة. لازم تتست على مشروع
  تجريبي قبل الإنتاج.
- **الجلسة بتتقفل فورًا لكن الـdevice ممكن يفضل شايل توكن** لحد ما يعمل refresh،
  وبعدها بيطلع بره. ده سلوك مقبول، بس لازم يتقال في الشاشة.
- **`service_role` في edge function**: أي خطأ في التحقق من `auth.uid()` = المستخدم
  يقدر يقفل جلسة حد تاني. الاختبار الإلزامي: طلب بـJWT لمستخدم A و`deviceId`
  بتاع مستخدم B لازم يرجّع 404 مش 200.
- الـ`session_id` بيتبدّل مع كل refresh (Supabase بيعمل rotate للجلسة)، فالتطبيق
  لازم يحدّثه مع كل `register_device_token`، وإلا القيمة بتقدم والـv2 بيقفل جلسة
  قديمة مش قائمة.

## خطوات التطبيق لما نقرر

1. تطبيق `alter table` + الـRPC (الملف ده مش patch قابل للتشغيل، مستند).
2. نشر `revoke-device` و`supabase functions deploy revoke-device`.
3. تعديل `saveDeviceToken` عشان يبعت `sessionId` من الـJWT.
4. تعديل `LinkedDevicesScreen`: الإجراء يبقى «تسجيل الخروج» + استدعاء الـfunction.
5. تستات: مستخدم A مابيقفلش جهاز B (404)، والجهاز الحالي مابيتقفلش من القايمة.

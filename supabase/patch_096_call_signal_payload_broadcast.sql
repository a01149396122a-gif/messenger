-- patch_096_call_signal_payload_broadcast.sql
--
-- المشكلة: إشارة المكالمة (SDP أو الـICE candidates) بتتكتب في call_signals،
-- والتريجر بيبعت رقمها ونوعها بس. يعني كل خطوة في الرنين = كتابة + بث +
-- قراءة كاملة للصف من العميل. على شبكة موبايل ده رحلة زيادة في كل خطوة،
-- ووقت الرنين بيطول.
--
-- الإصلاح: البث نفسه يشيل الـpayload. الكتابة في الجدول بتفضل زي ما هي
-- (المصدر المضمون والاحتياطي لو البث ضاع)، والعميل بيطبّق اللي جاله من البث
-- فورًا، ولو الإشارة وصلت مش بالترتيب بيرجع يقرا من الجدول.
--
-- آمن يتشغّل أكتر من مرة (create or replace). مفيش تغيير في الجداول ولا
-- الصلاحيات ولا أسماء الأحداث. الـpayload محدود أصلاً بـ32000 بايت
-- (constraint call_signals_payload_size).
--
-- التراجع: supabase/patch_096_call_signal_payload_broadcast_ROLLBACK.sql
-- حالة التنفيذ: **متطبّق على القاعدة الحية 2026-12-21 12:39 UTC**.
-- اتطبّق بتعديل جراحي على تعريف الدالة الحالي (استبدال سطر واحد جوه
-- jsonb_build_object) بعد ما اتاخد تعريفها القديم بـpg_get_functiondef
-- كنسخة تراجع، واتأكد بعدها بـpg_get_functiondef إن `'payload', new.payload`
-- موجود في الدالة المنشورة. لو احتجت ترجع للي قبل، شغّل هذا الملف كما هو
-- بعد حذف السطر الجديد، أو استخدم ملف التراجع المجاور.


begin;

create or replace function public.tg_broadcast_call_signal()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_chat uuid;
begin
  select c.chat_id into v_chat from public.call_sessions c where c.id = new.call_id;
  if v_chat is null then
    return null;
  end if;
  begin
    perform realtime.send(
      jsonb_build_object(
        'call_id',   new.call_id,
        'signal_id', new.id,
        'kind',      new.kind,
        'from_user', new.from_user,
        'payload',   new.payload
      ),
      'call_signal',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_broadcast_call_signal() from public, anon, authenticated;

commit;

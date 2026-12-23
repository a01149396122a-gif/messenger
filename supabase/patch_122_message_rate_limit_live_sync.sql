-- patch_122: مزامنة دالة حد سرعة الرسايل مع النسخة الحية
--
-- المشكلة: الدالة الشغالة على `messages` هي `public.tg_message_rate_limit`
-- (عبر التريجر `messages_a_rate_limit`). جسمها الحيّ مش موجود في الريبو خالص:
--
--   * الحيّ:  30 رسالة/10 ثواني على مستوى المرسل + 20 رسالة/10 ثواني في
--             المحادثة الواحدة، الاتنين `errcode = '53400'`، وفوقهم
--             `hint = 'retry_after_seconds=<n>'`.
--   * الريبو: `patch_001_security.sql:36` — حد واحد 15/10 ثواني،
--             `raise exception 'slow down'` من غير errcode.
--
-- يعني أي rebuild من الريبو بيرجّع سلوك أقدم وأضعف: الكلاينت بيدوّر على
-- 53400 في `send_rate_limit.dart`، فبيرجع يشوف P0001 ويعامل الحد كفشل عام.
--
-- و`patch_116_message_rate_limit_errcode.sql` عدّل `tg_rate_limit_message` —
-- دالة مش مربوطة بأي تريجر في الداتابيز (مفيش تريجر اسمه `messages_rate_limit`
-- شغال؛ التريجر اللي في `000a_schema.sql:161` مش موجود على المشروع).
-- فـpatch_116 مش ضار، بس مش نافع. سايبه زي ما هو بدل ما أعمل له revert
-- على بيئة مش متأكد إنه اتشغّل عليها.
--
-- الملف ده هو `pg_get_functiondef` للنسخة الحية بالحرف (md5
-- 76d8a5161cafa76da186e258dc92febe). تشغيله على الإنتاج no-op تام، والغرض
-- إن الريبو يعيد إنتاج اللي شغال فعلًا.
--
-- ⚠️ متغيّرش الجسم ده عشان «يتظبط»: ده المصدر الحقيقي. أي تعديل على السلوك
-- يبقى patch جديد فوقه.
--
-- آمن يتشغّل أكتر من مرة.

begin;

CREATE OR REPLACE FUNCTION public.tg_message_rate_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_recent    int;
  v_oldest    timestamptz;
  v_in_chat   int;
  v_chat_old  timestamptz;
  v_wait      int;
begin
  -- 1) السقف العام: كل رسايل المرسل في آخر 10 ثواني.
  select count(*), min(created_at)
    into v_recent, v_oldest
    from public.messages
   where sender_id = new.sender_id
     and created_at > now() - interval '10 seconds';

  if v_recent >= 30 then
    v_wait := greatest(1, ceil(extract(epoch from (v_oldest + interval '10 seconds' - now())))::int);
    raise exception 'slow down: % رسالة في 10 ثواني (الحد 30). جرّب تاني بعد % ثانية', v_recent, v_wait
      using errcode = '53400',
            hint = 'retry_after_seconds=' || v_wait;
  end if;

  -- 2) سقف المحادثة الواحدة: إغراق محادثة واحدة أسرع من السقف العام.
  select count(*), min(created_at)
    into v_in_chat, v_chat_old
    from public.messages
   where sender_id = new.sender_id
     and chat_id   = new.chat_id
     and created_at > now() - interval '10 seconds';

  if v_in_chat >= 20 then
    v_wait := greatest(1, ceil(extract(epoch from (v_chat_old + interval '10 seconds' - now())))::int);
    raise exception 'slow down: % رسالة في المحادثة دي في 10 ثواني (الحد 20). جرّب تاني بعد % ثانية', v_in_chat, v_wait
      using errcode = '53400',
            hint = 'retry_after_seconds=' || v_wait;
  end if;

  return new;
end;
$function$;

-- الربط: التريجر بيستدعي الدالة بالاسم، فـcreate or replace كفاية على
-- الإنتاج الحالي. بس أي rebuild من الريبو لازم يضمن إن التريجر موجود
-- ومربوط بالدالة دي — من غير السطرين دول، باتش الدالة بيمر وبيسيب الجدول
-- من غير حد سرعة خالص لو التريجر ما اتعملش.
drop trigger if exists messages_a_rate_limit on public.messages;
create trigger messages_a_rate_limit
  before insert on public.messages
  for each row execute function public.tg_message_rate_limit();

commit;

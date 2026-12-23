-- patch_116: تريجر حد سرعة الرسايل يرفع errcode = '53400'
--
-- المشكلة: tg_rate_limit_message كان بيرفع استثناء PL/pgSQL عادي
-- (raise exception 'rate limit: ...') من غير using errcode. النتيجة إن
-- PostgREST بيرجّع P0001، والكلاينت في send_rate_limit.dart بيدوّر على
-- 53400 بس - وده الكود اللي كل تريجرات الحد التانية في السكيما بتستخدمه
-- (البحث، جهات الاتصال، phone discovery).
--
-- يعني الرسالة اللي بتقع تحت الحد كانت بتتعامل كفشل عام: 3 محاولات وبعدها
-- failed. أي مستخدم عنده أكتر من 30 رسالة في طابور الأوفلاين كان بيخسر
-- رسايله كلها بدل ما تستنى وتتعاد.
--
-- التغيير: نفس الدالة بالظبط + errcode. آمن ومتوافق مع أي كلاينت قديم
-- (الكلاينت القديم بيتعامل مع P0001 و53400 بنفس الطريقة: فشل - فمفيش سلوك
-- بيتغيّر عليه للأسوأ، والكلاينت الجديد هو اللي بيستفيد).

create or replace function public.tg_rate_limit_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_recent int;
begin
  select count(*) into v_recent
    from public.messages
   where sender_id = new.sender_id
     and created_at > now() - interval '1 minute';

  if v_recent >= 30 then
    raise exception 'rate limit: 30 رسالة في الدقيقة كحد أقصى'
      using errcode = '53400';
  end if;
  return new;
end;
$$;

-- التريجر نفسه مالوش لازمة يتعاد إنشاؤه: create or replace function بيكفي،
-- والتريجر بيستدعي الدالة بالاسم.

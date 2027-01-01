-- patch_181_outbox_cron.sql
--
-- الشبكة الأمان لطابور الإشعارات: `run_notification_outbox()` كل دقيقة.
--
-- الحالة اللي الملف ده بيقفلها: الإرسال الفوري بقى جوّه مسار الحفظ
-- (`patch_085_push_dispatch_inline.sql` و`patch_111_message_mentions.sql:72`)،
-- فمعظم الرسايل بتتبعت في نفس اللحظة. بس أي صف فشل (شبكة، دالة الإرسال
-- رجّعت خطأ، جهاز مش مسجّل) بيفضل `pending` في `notification_outbox`.
-- وكل التعليقات في `patch_084`/`085`/`086` بتفترض إن فيه
-- `run_notification_outbox()` شغالة **كل دقيقة** بتلقط الصفوف دي — والدالة
-- دي مكانتش موجودة في الشجرة أصلًا (اسمها بيظهر في التعليقات بس).
--
-- يعني من غير الملف ده: أول فشل في الإرسال = صف مدفون للأبد، والمستخدم
-- مش هياخد إشعار تاني لنفس الرسالة.
--
-- `dispatch_notification_outbox(p_limit)` موجودة ومجرَّبة
-- (`patch_174_push_dispatch_reliability.sql:27`). الملف ده بيعرّف الغلاف
-- اللي بيناديها بالـ50 وبس، ويجدوله.
--
-- آمن يتنفّذ أكتر من مرة: `create or replace` + إلغاء الجدولة القديمة قبل
-- إعادة إنشائها بنفس الاسم الثابت.
--
-- مفيش تعديل على أي بيانات — تعريف دالة وجدولة بس.

create or replace function public.run_notification_outbox()
returns integer
language plpgsql
security definer
-- `''` مش `public`: مع search_path ثابت على public أي كائن مش موجود
-- بيتحل من مخطط المستخدم، وده اللي البوابة بتمنعه.
set search_path = ''
as $$
declare
  sent integer;
begin
  -- 50 سطر في الدورة: سقف صغير عشان الدورة ما تتطوّلش وتزحم الدورة اللي
  -- بعدها. اللي يفضل بيتلقط في الدورة الجاية.
  select public.dispatch_notification_outbox(50) into sent;
  return coalesce(sent, 0);
exception
  when others then
    -- أي خطأ في دورة واحدة ما يقفلش الجدولة: بيتسجّل وبس، والدورة الجاية
    -- بتحاول تاني. من غير ده خطأ واحد بيفضل يرمي كل دقيقة في اللوج.
    raise warning 'run_notification_outbox: %', sqlerrm;
    return 0;
end;
$$;

comment on function public.run_notification_outbox() is
  'دورة طابور الإشعارات: بينادي dispatch_notification_outbox(50) ويرجّع عدد اللي اتبعت. شبكة أمان للصفوف اللي فشلت في الإرسال الفوري.';

-- مفيش استدعاء مباشر من العميل: الجدولة بس اللي بتناديها.
revoke all on function public.run_notification_outbox() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'notification-outbox') then
      perform cron.unschedule('notification-outbox');
    end if;
    perform cron.schedule(
      'notification-outbox',
      '* * * * *',
      'select public.run_notification_outbox();'
    );
    raise notice 'notification-outbox مجدولة كل دقيقة';
  else
    raise notice 'pg_cron مش متاح — الدالة اتعملت بس الجدولة لأ';
  end if;
exception
  when others then
    raise notice 'جدولة notification-outbox فشلت: %', sqlerrm;
end;
$$;

-- patch_187_member_removed_signal.sql
--
-- المشكلة (بلاغ عبدالله، ٣١ ديسمبر):
--   المالك بيشيل عضو، والعضو التطبيق مفتوح عنده على قايمة المحادثات —
--   الجروب بيفضل ظاهر عنده لحد ما يعمل login جديد.
--
-- السبب:
--   `tg_member_removed` بيبعت `member_removed` على `chat:<chat_id>` بس.
--   وسياسة الاستقبال على `realtime.messages` بتشترط
--   `public.is_chat_member(realtime_topic_chat())`. التريجر AFTER DELETE،
--   يعني لحظة الإرسال الصف اتشال خلاص والعضو مبقاش member — فالتوصيل
--   بيترفض للشخص الوحيد اللي محتاج الإشارة.
--
-- الحل:
--   نفس مسار الإضافة (`patch_171`): إشارة على قناة العضو الشخصية
--   `user:<uid>`، واللي بتوصل له بعد ما يتشال.
--
--   بنسيب الإرسال على `chat:<chat_id>` زي ما هو — الأعضاء الباقيين
--   بيعتمدوا عليه لتحديث قايمة الأعضاء لحظيًا. الحدثين مختلفين:
--     chat:<id>  → 'member_removed' (الباقيين: حد خرج)
--     user:<uid> → 'chat_removed'   (اللي خرج: الجروب ده مش بتاعك)
--
--   `realtime.send` ملفوف في `exception when others then null` زي باقي
--   التريجرات: فشل البث مايكسرش عملية الإزالة.

begin;

create or replace function public.tg_member_removed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    perform realtime.send(
      jsonb_build_object('event', 'member_removed', 'user_id', old.user_id),
      'member_removed',
      'chat:' || old.chat_id::text,
      true
    );
  exception when others then null;
  end;

  -- قناة العضو اللي اتشال: هي القناة الوحيدة اللي لسه بتوصله في اللحظة دي.
  begin
    perform realtime.send(
      jsonb_build_object('event', 'chat_removed', 'chat_id', old.chat_id),
      'chat_removed',
      'user:' || old.user_id::text,
      true
    );
  exception when others then null;
  end;

  return null;
end;
$$;

-- الصلاحيات زي ما هي: الدالة بتتنادى من تريجر بس.
revoke execute on function public.tg_member_removed() from public, anon, authenticated;

commit;

-- للتحقق بعد التشغيل:
--   select prosrc like '%user:%' as sends_to_user, prosrc like '%chat:%' as sends_to_chat
--     from pg_proc where proname = 'tg_member_removed';
--   -- لازم الاتنين true.

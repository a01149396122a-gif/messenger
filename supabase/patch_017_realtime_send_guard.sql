-- patch_017_realtime_send_guard.sql
--
-- المشكلة: 000a_schema.sql (اللي اتشغّل فعلاً في الإنتاج) فيه `perform realtime.send(...)`
-- في تريجرين من غير أي عزل:
--   * public.tg_broadcast_message()   — البث بعد كل رسالة جديدة
--   * public.tg_member_removed()      — البث لما عضو يتشال
--
-- يعني لو realtime.send رمى أي استثناء (قناة مش موجودة، صلاحية، ضغط على الريل تايم،
-- تغيير في واجهة الدالة)، الاستثناء بيطلع من التريجر ويفشل العملية نفسها:
-- حفظ الرسالة يفشل، أو حذف العضو يفشل. ده مش مقصود: البث تحسين، مش شرط لنجاح الكتابة.
-- العميل عنده بالفعل catchUp بيسحب اللي فاته، فالرسالة لازم تتحفظ حتى لو الإشارة ضاعت.
--
-- الإصلاح: إعادة إنشاء الدالتين بنفس المنطق بالحرف، وحوالين realtime.send
-- بلوك `begin … exception when others then null; end;` بس. مفيش أي تغيير في
-- البيانات، ولا في الأعمدة، ولا في الصلاحيات، ولا في اسم الحدث أو الـ topic.
--
-- آمن يتشغّل أكتر من مرة (create or replace). التريجرات نفسها مش بتتلمس.

begin;

create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  -- إشارة بس: مفيش نص ولا محتوى في الـ payload.
  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id', new.chat_id,
        'seq', new.seq,
        'event', tg_op
      ),
      'message_changed',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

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
  return null;
end;
$$;

-- الصلاحيات زي ما هي: الدالتين بيتنادوا من تريجر بس، ومحدش بياخد execute.
revoke execute on function public.tg_broadcast_message() from public, anon, authenticated;
revoke execute on function public.tg_member_removed()   from public, anon, authenticated;

commit;

-- للتحقق بعد التشغيل (لازم يرجع صفرين):
--   select count(*) from pg_proc
--    where proname in ('tg_broadcast_message','tg_member_removed')
--      and prosrc not like '%exception when others then null%';

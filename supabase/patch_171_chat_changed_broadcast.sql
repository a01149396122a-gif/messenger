-- patch_171_chat_changed_broadcast.sql
--
-- المشكلة (بناء ٣٢٧، بلاغ متكرر):
--   واحد بيعمل جروب ويضيف التاني، وقايمة التاني مافيهاش الجروب لحد ريلود
--   كامل (٤٠ ثانية مرة، و١٣٠ ثانية مرة تانية). في نفس الوقت الشارات
--   ومعاينات الرسايل في نفس القايمة بتتحدث لايف.
--
-- السبب:
--   قناة `user:<uid>` بتبعت `message_changed` بس، واللي بيبعته
--   `tg_broadcast_message` (تريجر على `public.messages`). جروب جديد لسه
--   مفيهوش ولا رسالة = مفيش أي حدث على قناة العضو الجديد، والقايمة
--   مابتعرفش إن فيه محادثة جديدة إلا من `boot_snapshot` في ريلود كامل.
--
-- الحل:
--   تريجر على `chat_members` بعد الإدخال بيبعت `chat_changed` على
--   `user:<user_id>` — إشارة بس (chat_id)، والتطبيق بيقرا الصف بنفسه
--   فـ RLS بتتطبق زي ما هي. التطبيق بيسمع الحدث ده في `UserRealtime`
--   وبيمرّره على نفس مسار تحديث القايمة.
--
--   التريجر بيغطي الحالتين: إنشاء جروب (المُنشئ والأعضاء كلهم صفوف جديدة
--   في `chat_members`) وضافة عضو لمحادثة موجودة.
--
--   `realtime.send` ملفوف في `exception when others then null` زي باقي
--   التريجرات: فشل البث مايكسرش إدخال العضوية أبدًا.

begin;

create or replace function public.tg_broadcast_chat_member()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    perform realtime.send(
      jsonb_build_object('chat_id', new.chat_id, 'event', 'chat_changed'),
      'chat_changed',
      'user:' || new.user_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

drop trigger if exists chat_members_broadcast on public.chat_members;
create trigger chat_members_broadcast
  after insert on public.chat_members
  for each row execute function public.tg_broadcast_chat_member();

revoke execute on function public.tg_broadcast_chat_member() from public, anon, authenticated;

commit;

-- patch_034_reaction_broadcast.sql
-- إشارات ردود الفعل على نفس قناة المحادثة.
--
-- قبل الترحيل ده، العميل كان بيفتح قناة Realtime زيادة لكل محادثة مفتوحة
-- (reactions:<chat_id>) ويشترك في تغييرات جدول message_reactions على مستوى
-- الداتابيز. يعني: اتصال إضافي لكل محادثة، وأي تفاعل في أي محادثة بيوصل
-- لكل الأجهزة المفتوحة على أي محادثة، وكل جهاز بيعيد السؤال من الأول.
--
-- بعد الترحيل: تريجر صغير بيبعت إشارة فيها message_id على قناة المحادثة
-- 'chat:<id>' — نفس القناة اللي الرسايل بتيجي عليها (نفس نمط patch_018
-- و patch_032). الإشارة مفيهاش الإمبوجي ولا مين عمله: العميل بيقرأ الجدول
-- بنفسه، فـ RLS بتتحقق على كل قراءة زي ما هي.
--
-- لازم يتطبق قبل ما Features.reactionsOnChatChannel تفضل true؛ لو الترحيل
-- ما اشتغلش، رجّع المفتاح false في lib/config/features.dart والعميل هيرجع
-- للطريقة القديمة.

begin;

create or replace function public.tg_broadcast_reaction()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_message uuid := coalesce(new.message_id, old.message_id);
  v_chat    uuid;
begin
  -- الجدول مفيهوش chat_id، فبنجيبه من الرسالة نفسها.
  select m.chat_id into v_chat from public.messages m where m.id = v_message;
  if v_chat is null then
    return null;
  end if;

  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id', v_chat,
        'message_id', v_message,
        'event', tg_op
      ),
      'reaction_changed',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_broadcast_reaction() from public, anon, authenticated;

drop trigger if exists message_reactions_broadcast on public.message_reactions;
create trigger message_reactions_broadcast
  after insert or update or delete on public.message_reactions
  for each row
  execute function public.tg_broadcast_reaction();

commit;

-- اختياري (مش متشغّل هنا): الجدول مش محتاج يبقى في publication الـ Realtime
-- خلاص، لأن مفيش عميل جديد بيشترك في تغييراته. بس النسخ القديمة من التطبيق
-- لسه بتعتمد على الاشتراك ده، فلو شيلناه دلوقتي التفاعلات هتقف عند اللي
-- عنده نسخة قديمة. سيبها لحد ما النسخة الجديدة تنتشر:
--
-- alter publication supabase_realtime drop table public.message_reactions;

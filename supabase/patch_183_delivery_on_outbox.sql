-- ============================================================
-- patch_183_delivery_on_outbox.sql
-- DATE:       2026-12-30
-- STATUS:     DRAFT — محتاج تأكيد أسماء الأعمدة من القاعدة قبل التطبيق
-- DEPENDS_ON: patch_085 (last_delivered_seq + tg_delivery_receipt)،
--             patch_174 (check_notification_outbox)
-- TOUCHES:    public.notification_outbox (trigger)، public.chat_members
-- ROLLBACK:   patch_183_delivery_on_outbox_ROLLBACK.sql
-- ============================================================
--
-- بلاغ التسليم من السيرفر وقت قبول FCM — من غير نشر Edge Function.
--
-- المشكلة: ✓✓ عند المرسل كانت بتعتمد على بلاغ جهاز المستقبل. على أندرويد
-- الجهاز ممكن يكون مجمّد (XOS/أندرويد ١٥)، فمحرك Flutter ما بيقومش يبعت
-- البلاغ، والمرسل يفضل شايف ✓ واحدة.
--
-- الحل: `check_notification_outbox` بتحوّل صف الـoutbox لـ`sent` لما
-- `net.http_post` يرجع 2xx، وبتخزّن رد الدالة في `last_error`
-- (patch_174). التريجر ده بيلقط اللحظة دي ويعلّم التسليم — نفس تعريف واتساب.
--
-- **مش بنعلّم لو الرد `{"sent":0,...}`**: 2xx معناها إن الدالة اشتغلت، مش
-- إن FCM قبل. رد فيه `sent:0` معناه كل التوكنات ميتة/فاضية، ومفيش جهاز
-- استلم — فمفيش ✓✓.
--
-- آمن يتنفّذ أكتر من مرة: `create or replace` + `drop trigger if exists`.
-- مفيش تعديل على بيانات موجودة — تعريف دالة وتريجر بس.
-- ============================================================

begin;

create or replace function public.tg_outbox_delivered()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_seq bigint;
begin
  -- الرد لازم يقول إن توكن واحد على الأقل اتقبل.
  if coalesce(new.last_error, '') !~ '"sent"[[:space:]]*:[[:space:]]*[1-9]' then
    return new;
  end if;

  select m.seq into v_seq from public.messages m where m.id = new.message_id;
  if v_seq is null then
    return new;
  end if;

  -- greatest + شرط `<` = ما نرجعش لورا أبدًا، ومفيش كتابة لو القيمة أحدث.
  update public.chat_members cm
     set last_delivered_seq = greatest(coalesce(cm.last_delivered_seq, 0), v_seq)
   where cm.chat_id = new.chat_id
     and cm.user_id = new.user_id
     and coalesce(cm.last_delivered_seq, 0) < v_seq;

  return new;
end;
$$;

comment on function public.tg_outbox_delivered() is
  'بلاغ تسليم من السيرفر بعد قبول FCM: بيعلّم chat_members.last_delivered_seq من صف الـoutbox اللي حالته sent.';

revoke all on function public.tg_outbox_delivered() from public, anon, authenticated;

-- `when` بيمنع التكرار: الصف بيدخل مرة واحدة بس لما الحالة تتغيّر لـsent.
drop trigger if exists outbox_delivered on public.notification_outbox;
create trigger outbox_delivered
after update of status on public.notification_outbox
for each row
when (new.status = 'sent' and old.status is distinct from 'sent')
execute function public.tg_outbox_delivered();

commit;

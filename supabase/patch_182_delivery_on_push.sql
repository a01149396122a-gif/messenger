-- patch_182_delivery_on_push.sql
--
-- بلاغ التسليم من السيرفر وقت قبول FCM.
--
-- المشكلة اللي بيقفلها: علامة ✓✓ عند المرسل كانت بتعتمد على بلاغ
-- `mark_delivered` من **جهاز المستقبل**. وعلى أندرويد الجهاز ممكن يكون
-- مجمّد (XOS/Transsion، وأندرويد ١٥ بقسوة أكبر)، فمحرك Flutter ما بيقومش
-- أصلاً يبعت البلاغ — والمرسل يفضل شايف ✓ واحدة لحد ما المستقبل يفتح
-- التطبيق. وده بالظبط شكوى «الرسالة بتوصل بس العلامة صح واحدة».
--
-- رد FCM الناجح معناه إن الرسالة وصلت لجهاز المستقبل. فالسيرفر بيعلّمها
-- «اتسلّمت» في اللحظة دي — نفس تعريف واتساب.
--
-- `mark_delivered(uuid, bigint)` الموجودة بتعتمد على `auth.uid()` (العميل
-- اللي بينادي). السيرفر مالوش مستخدم، فمحتاج نسخة بتاخد المستخدم صراحة.
--
-- الأمان: الدالة `security definer` و**مش ممنوحة** لأي دور عميل — الـservice
-- role بس هو اللي بيقدر يناديها (بيتخطى RLS والـgrants). أي عميل عادي
-- بياخد 42501.
--
-- آمنة تتكرّر: بتاخد `greatest` مع الرقم القديم، فمش بترجع لورا أبدًا.
-- ومفيش أي تعديل على بيانات موجودة — تعريف دالة بس.

create or replace function public.mark_delivered_server(
  p_chat uuid,
  p_user uuid,
  p_seq bigint
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  capped bigint;
  prior bigint;
begin
  if p_chat is null or p_user is null then
    return 0;
  end if;

  select c.seq, m.last_delivered_seq into capped, prior
    from public.chats c
    join public.chat_members m on m.chat_id = c.id
   where c.id = p_chat and m.user_id = p_user
   for update of m;

  if not found then
    return 0;
  end if;

  -- ما نعديش آخر رسالة في المحادثة، وما نرجعش لورا.
  capped := least(capped, greatest(coalesce(p_seq, 0), 0));
  if capped <= coalesce(prior, 0) then
    return coalesce(prior, 0);
  end if;

  update public.chat_members
     set last_delivered_seq = capped
   where chat_id = p_chat and user_id = p_user;

  -- التريجر `tg_delivery_receipt` (patch_085) بيبث البلاغ للمرسل تلقائيًا.
  return capped;
end;
$$;

comment on function public.mark_delivered_server(uuid, uuid, bigint) is
  'بلاغ تسليم من السيرفر بعد قبول FCM — للمستخدم المحدد صراحة، بلا auth.uid. للـservice role بس.';

revoke all on function public.mark_delivered_server(uuid, uuid, bigint)
  from public, anon, authenticated;

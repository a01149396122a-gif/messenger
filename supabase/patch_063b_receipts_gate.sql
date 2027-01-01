-- بوابة إيصالات القراءة على الدالة اللايف.
--
-- ليه مش patch_063؟ لأن 063 مكتوبة على أساس `private.settings_read_progress`
-- و`private.settings_receipts_on` — **مش موجودين في الداتابيز اللايف**، وتطبيقها
-- كان هيخلّي كل نداء `mark_read` يرمي `relation does not exist` ويوقف
-- إيصالات القراءة تمامًا. وكمان كانت بتشيل تحديث `last_delivered_seq`
-- اللي جاي من patch_085.
--
-- ده بياخد جسم الدالة اللايف زي ما هو (مطابق لـpatch_085) وبيضيف بوابة واحدة:
-- لو المستخدم قافل `read_receipts` بنفسه من الإعدادات، `last_read_seq` مش
-- بيتحدّث — يعني المرسل مايشوفش ✓✓. و`last_delivered_seq` بيفضل بيتحدّث دايمًا
-- لأنه تسليم مش قراءة.
--
-- مفيش صف تفضيل = مفعّلة (وده الافتراضي المطلوب).

begin;

create or replace function public.mark_read(p_chat uuid, p_seq bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := (select auth.uid());
  v_chat_seq bigint;
  v_new bigint;
  v_receipts boolean;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;
  select seq into v_chat_seq from public.chats where id = p_chat;
  if v_chat_seq is null then raise exception 'chat not found'; end if;

  -- for share عشان تتسلسل مع تغيير الإعداد من التطبيق: القفل الصريح بيكسب.
  select read_receipts into v_receipts
    from public.privacy_settings where user_id = v_me for share;

  update public.chat_members set
      last_delivered_seq = greatest(
        coalesce(last_delivered_seq, 0),
        least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
      ),
      last_read_seq = case
        when v_receipts is false then last_read_seq
        else greatest(
          coalesce(last_read_seq, 0),
          least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
        )
      end
    where chat_id = p_chat and user_id = v_me
    returning last_read_seq into v_new;

  return coalesce(v_new, 0);
end;
$$;

revoke all on function public.mark_read(uuid, bigint) from public, anon, authenticated;
grant execute on function public.mark_read(uuid, bigint) to authenticated;

commit;

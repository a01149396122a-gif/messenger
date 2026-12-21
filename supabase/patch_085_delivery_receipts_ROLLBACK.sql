-- patch_085_delivery_receipts_ROLLBACK.sql
-- رجوع patch_085: يشيل عدّاد التسليم والدوال الجديدة، ويرجّع mark_read
-- لنسخة patch_062 بالحرف. العميل الجديد بيفضل شغال بعد الرجوع: بيسأل عن
-- الدوال، مش لاقيها، فبيرسم ✓ واحدة للسقف المفقود (وضع آمن، مش خطأ).
--
-- تنفيذ الرجوع بيمسح آخر رقم تسليم معروف لكل الأعضاء. الرسايل نفسها
-- والقراءة مش بيتأثروا.

begin;

drop trigger if exists chat_members_delivery_receipt on public.chat_members;
drop function if exists public.tg_delivery_receipt();
drop function if exists public.mark_delivered(uuid, bigint);
drop function if exists public.chat_delivery_ceiling(uuid);
drop function if exists public.chat_read_ceiling(uuid);

create or replace function public.mark_read(p_chat uuid, p_seq bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := (select auth.uid());
  v_chat_seq bigint;
  v_new bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;
  select seq into v_chat_seq from public.chats where id = p_chat;
  if v_chat_seq is null then raise exception 'chat not found'; end if;
  update public.chat_members set last_read_seq = greatest(
      coalesce(last_read_seq, 0),
      least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
    )
    where chat_id = p_chat and user_id = v_me
    returning last_read_seq into v_new;
  return coalesce(v_new, 0);
end;
$$;
revoke all on function public.mark_read(uuid,bigint) from public, anon, authenticated;
grant execute on function public.mark_read(uuid,bigint) to authenticated;

alter table public.chat_members drop column if exists last_delivered_seq;

commit;

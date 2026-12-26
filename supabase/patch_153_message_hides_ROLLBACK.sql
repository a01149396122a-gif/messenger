-- ============================================================
--  patch_153 ROLLBACK — رجّع «حذف عندي» لسلوكها القديم
-- ============================================================
-- بيرجّع:
--   ١) السياسة messages_select_member لتعريف patch_151 (من غير شرط الإخفاء).
--   ٢) الدالة delete_my_messages(p_ids uuid[]) لنصها القديم اللي كان بيعمل
--      update على messages (سلوك «حذف للجميع» — ده اللي الباتش بيصلحه).
--   ٣) حذف جدول public.message_hides.
--
-- تحذير: تشغيل الملف ده بيرجّع العيب (حذف الرسالة للطرفين). استخدمه بس لو
-- الباتش عمل مشكلة أكبر.
-- ============================================================

begin;

-- ١) السياسة — تعريف patch_151
drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (
    public.is_chat_member(chat_id)
    and (expires_at is null or expires_at > now())
    and seq > coalesce(
      (select cm.cleared_seq
         from public.chat_members cm
        where cm.chat_id = messages.chat_id
          and cm.user_id = (select auth.uid())),
      0
    )
  );

-- ٢) الدالة — النص القديم (كان بيحذف الرسالة فعليًا)
create or replace function public.delete_my_messages(p_ids uuid[])
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_n int;
begin
  if v_me is null then
    raise exception 'not signed in';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required';
  end if;
  if p_ids is null then
    return 0;
  end if;
  if array_length(p_ids, 1) is null
     or array_length(p_ids, 1) < 1
     or array_length(p_ids, 1) > 200 then
    raise exception 'between 1 and 200 ids at a time';
  end if;
  if not private.bump_rate('bulkdel:' || v_me::text, 30, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  with targets as (
    select distinct m.id, m.chat_id, m.seq
      from public.messages m
     where m.id = any(p_ids)
       and m.sender_id = v_me
       and m.deleted_at is null
  ), upd as (
    update public.messages m
       set deleted_at = now()
      from targets t
     where m.id = t.id
    returning m.id, m.chat_id, m.seq
  )
  select count(*) into v_n from upd;

  return v_n;
end;
$$;

-- ٣) الجدول
drop table if exists public.message_hides;

commit;

-- ============================================================
--  patch_151 ROLLBACK — رجّع سياسة patch_086 حرفيًا
-- ============================================================
-- بترجّع messages_select_member لشكلها بعد 086: العضوية + شرط الوقت بس،
-- من غير شرط cleared_seq. استخدمها لو الـpatch عمل مشكلة.
-- ============================================================

drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (
    public.is_chat_member(chat_id)
    and (expires_at is null or expires_at > now())
  );

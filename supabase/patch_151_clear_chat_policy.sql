-- ============================================================
--  patch_151 — رجّع شرط "مسح المحادثة" لسياسة قراءة الرسايل
-- ============================================================
-- ليه: patch_013 عمل سياسة messages_select_member بشرطين:
--   public.is_chat_member(chat_id)
--   و seq > coalesce(cleared_seq, 0)
--
-- وبعدين patch_086 (الرسايل المختفية) عمل drop وأعاد إنشاء نفس السياسة
-- بشرط الوقت بس، فشرط cleared_seq ضاع بالغلط. النتيجة: "امسح المحادثة"
-- بقى بيخفي الرسايل من الواجهة بس، والصفوف القديمة لسه بتتقري من قاعدة
-- البيانات لأي عميل (أول sync كامل بعد كده بترجع تظهر تاني).
--
-- الإصلاح: نفس السياسة بالشرطين مع بعض، من غير أي تغيير تاني:
--   * العضوية زي ما هي (is_chat_member)
--   * شرط الوقت اللي جابه 086 زي ما هو (expires_at)
--   * وشرط المسح اللي كان في 013 زي ما هو (seq > cleared_seq)
--
-- مقصود إن الشرطين متجمّعين في سياسة واحدة: أي patch جاي بيعيد إنشاء
-- السياسة لازم ينقل الاتنين، مش واحد بس.
--
-- التراجع: patch_151_clear_chat_policy_ROLLBACK.sql
-- ============================================================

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

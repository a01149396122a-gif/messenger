-- patch_180_call_direct_only_ROLLBACK.sql
--
-- رجوع POLICY-001 لسياسته الأصلية: النص ده منقول حرفيًا من
-- patch_079_voice_calls.sql:116-130 (سياسة `call_sessions_insert` قبل شرط
-- نوع المحادثة). مفيش أي بيانات بتتغير: السياسة بس.
--
-- يُنفَّذ لو المكالمات الفردية اتأثرت بأي شكل بعد patch_180.

begin;

drop policy if exists call_sessions_insert on public.call_sessions;

create policy call_sessions_insert
  on public.call_sessions for insert
  to authenticated
  with check (
    caller_id = (select auth.uid())
    and public.is_chat_member(chat_id)
    and exists (
      select 1 from public.chat_members m
       where m.chat_id = call_sessions.chat_id
         and m.user_id = call_sessions.callee_id
    )
  );

commit;

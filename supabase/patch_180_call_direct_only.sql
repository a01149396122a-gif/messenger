-- patch_180_call_direct_only.sql
--
-- POLICY-001: قيد «المكالمة الفردية» كان في الواجهة بس.
--
-- الحالة قبل الباتش (patch_079_voice_calls.sql:116-130): سياسة الإدراج في
-- `call_sessions` بتشترط إن المتصل = auth.uid()، وإنه عضو في المحادثة، وإن
-- المتصل بيه عضو فيها. مش بتشترط إن نوع المحادثة `direct`، فأي عميل تاني
-- (أو نداء مباشر على الـAPI) يقدر يفتح جلسة مكالمة في محادثة مجموعة.
--
-- إشارات المكالمة نفسها (`call_signals`) محصورة بالفعل على المشاركين عن طريق
-- `is_call_participant(call_id)` في سياسة القراءة والإدراج، فالناقص هو شرط
-- نوع المحادثة وحده.
--
-- آمن للتراجع: الباتش بيستبدل سياسة واحدة، والرجوع = إعادة إنشاء نفس السياسة
-- من patch_079 (النص موجود هناك حرفيًا).
--
-- ⚠️ التنفيذ بعد موافقة صاحب المنتج على النص ده بالحرف.

begin;

drop policy if exists call_sessions_insert on public.call_sessions;

create policy call_sessions_insert
  on public.call_sessions for insert
  to authenticated
  with check (
    caller_id = (select auth.uid())
    and public.is_chat_member(chat_id)
    and exists (
      select 1
        from public.chats ch
       where ch.id = call_sessions.chat_id
         and ch.type = 'direct'
    )
    and exists (
      select 1
        from public.chat_members m
       where m.chat_id = call_sessions.chat_id
         and m.user_id = call_sessions.callee_id
    )
  );

commit;

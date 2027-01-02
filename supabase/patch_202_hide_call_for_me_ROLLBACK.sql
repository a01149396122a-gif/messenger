-- ============================================================
-- patch_202_hide_call_for_me_ROLLBACK.sql
-- رجوع patch_202 «إخفاء المكالمة من سجلي».
--
-- الترتيب: الدالة، بعدين السياسة ترجع لنسخة patch_079، بعدين العمودين.
--
-- ⚠️ العمودين بيتشالوا، فكل «إخفاء» اتسجّل بيرجع ملغي (المكالمة تظهر
-- تاني للطرف اللي خبّاها). متستخدمهوش إلا لو الإصلاح كسر مسار حقيقي.
-- ============================================================

begin;

-- ١) الدالة
drop function if exists public.hide_call_for_me(uuid);

-- ٢) سياسة القراءة ترجع لنسخة patch_079 (من غير شرط الإخفاء)
drop policy if exists call_sessions_select on public.call_sessions;
create policy call_sessions_select
  on public.call_sessions for select
  to authenticated
  using (
    public.is_chat_member(chat_id)
    and (caller_id = (select auth.uid()) or callee_id = (select auth.uid()))
  );

-- ٣) العمودين
alter table public.call_sessions
  drop column if exists hidden_for_caller,
  drop column if exists hidden_for_callee;

commit;

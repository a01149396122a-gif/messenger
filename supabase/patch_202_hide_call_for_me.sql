-- ============================================================
-- patch_202_hide_call_for_me.sql
-- ============================================================
-- التاريخ: 2027-01-01
--
-- اتنفّذ على البرودكشن ٢٠٢٧-٠١-٠١ الساعة ٠٢:٤٤، واتجمع في الملف ده بعد ما
-- حارس التطابق (CI) لقاه مش في الريبو.
--
-- الغرض: «إخفاء المكالمة من سجلي». عمودين على `call_sessions` بيتحددوا
-- للطرف اللي بيخفي بس، وسياسة القراءة بتستثني الصف على الطرف اللي خبّاه —
-- والطرف التاني بيفضل شايف المكالمة.
--
-- الملف ده هو الحالة الحيّة بالحرف: `pg_get_functiondef` للدالة،
-- و`information_schema.columns` للعمودين، و`pg_policies` للسياسة.
--
-- آمن على قاعدة فيها النسخة الحيّة: نفس الجسم، نفس الأعمدة، نفس السياسة،
-- نفس الـACL (postgres + authenticated على الدالة).
-- ============================================================

begin;

alter table public.call_sessions
  add column if not exists hidden_for_caller boolean not null default false,
  add column if not exists hidden_for_callee boolean not null default false;

drop policy if exists call_sessions_select on public.call_sessions;
create policy call_sessions_select
  on public.call_sessions for select
  to authenticated
  using (
    public.is_chat_member(chat_id)
    and (caller_id = (select auth.uid()) or callee_id = (select auth.uid()))
    and not (case when caller_id = (select auth.uid())
                  then hidden_for_caller else hidden_for_callee end)
  );

CREATE OR REPLACE FUNCTION public.hide_call_for_me(p_call uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.call_sessions
     set hidden_for_caller = case when caller_id = auth.uid() then true else hidden_for_caller end,
         hidden_for_callee = case when callee_id = auth.uid() then true else hidden_for_callee end
   where id = p_call
     and (caller_id = auth.uid() or callee_id = auth.uid());
$function$;

revoke all on function public.hide_call_for_me(uuid) from public, anon;
grant execute on function public.hide_call_for_me(uuid) to authenticated;

commit;

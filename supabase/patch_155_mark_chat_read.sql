-- patch_155_mark_chat_read.sql
-- «قراءة الكل» و«تحديد كمقروء» من قايمة المحادثات.
-- NOT APPLIED — الملف بس، للمراجعة والتطبيق من وكيل Supabase.
--
-- المشكلة: `mark_read(p_chat, p_seq)` بتحترم الرقم اللي العميل بيبعته ومحدود
-- بسقف المحادثة (`least(p_seq, chats.seq)`). القايمة عند العميل ممكن تكون
-- نسخة قديمة (اتحمّلت قبل وصول آخر رسالة)، فالرقم اللي بيتبعت أقل من آخر
-- رسالة، والسيرفر بيسجّله زي ما هو، وآخر رسالة تفضل «غير مقروءة» — والزرار
-- يقول «اتعلّمت» والشارة زي ما هي.
--
-- الحل: دالة بتقرا السقف من السيرفر نفسه، فمفيش رقم قديم يتبعت من العميل.
--   * SECURITY DEFINER + is_chat_member: مش عضو = استثناء، مفيش تسجيل.
--   * last_read_seq بيطلع لـ`chats.seq` بس (greatest مع القيمة الحالية)،
--     مفيش سقف أعلى ومفيش نزول لتحت.
--   * بترجّع الرقم الجديد.
--   * execute لـauthenticated بس (زي mark_read).
--
-- توافق: الكلاينت بينادي الدالة الأول، ولو مش موجودة على القاعدة
-- (PGRST202/42883) بيرجع لـ`mark_read` بالرقم المحسوب. يعني البيلد شغال
-- على قاعدة قديمة وعلى جديدة.
--
-- آمن يتشغّل أكتر من مرة: `create or replace` + grant idempotent.
-- ============================================================
begin;

create or replace function public.mark_chat_read(p_chat uuid)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_seq bigint;
  v_new bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;

  select seq into v_seq from public.chats where id = p_chat;
  if v_seq is null then raise exception 'chat not found'; end if;

  update public.chat_members
     set last_read_seq = greatest(coalesce(last_read_seq, 0), v_seq)
   where chat_id = p_chat
     and user_id = v_me
  returning last_read_seq into v_new;

  return coalesce(v_new, 0);
end;
$$;

revoke execute on function public.mark_chat_read(uuid) from public, anon;
grant  execute on function public.mark_chat_read(uuid) to authenticated;

commit;

-- ============================================================
-- التحقق بعد التطبيق (نفس اللي في تقرير التسليم):
--   1) select proname, prosecdef from pg_proc
--       where proname = 'mark_chat_read';        -- صف واحد، prosecdef = true
--   2) select has_function_privilege('authenticated',
--              'public.mark_chat_read(uuid)', 'execute');   -- true
--   3) من التطبيق: «قراءة الكل» على محادثة عليها شارة — الشارة والعداد
--      بيختفوا من غير سكرول ولا إعادة تشغيل، والنداء بيرجّع رقم > 0.
-- ============================================================

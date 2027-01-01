-- ============================================================
--  patch_147 — تطبيق الحظر على كل الكتابة (v2)
-- ============================================================
-- patch_141 منع الإرسال بس (سياسة restrictive على إدخال messages).
-- الحظر الكامل لازم يمنع كمان: إنشاء محادثة، إنشاء مجموعة، رفع ميديا،
-- وإصدار دعوة — والمنع في قاعدة البيانات مش في الواجهة.
--
-- الطريقة: نفس الحارس `account_can_send()` (patch_141) بيدخل في سياسات
-- restrictive على جداول الكتابة. السياسة restrictive بتتجمّع بـ AND مع
-- سياسات الإدخال الموجودة، فمش بتلغيها — بتضيف شرط «حساب نشط».
--
-- آمن يتشغّل أكتر من مرة: drop policy if exists قبل كل create.
-- الرجوع: patch_147_account_enforcement_ROLLBACK.sql
-- ============================================================

begin;

-- ١) إنشاء محادثة أو مجموعة
drop policy if exists chats_active_account on public.chats;
create policy chats_active_account
  on public.chats as restrictive
  for insert to authenticated
  with check (public.account_can_send());

-- ٢) إصدار أكواد دعوة
do $$
begin
  if to_regclass('public.invites') is not null then
    execute 'drop policy if exists invites_active_account on public.invites';
    execute 'create policy invites_active_account on public.invites '
         || 'as restrictive for insert to authenticated '
         || 'with check (public.account_can_send())';
  end if;
end $$;

-- ٣) رفع الميديا على bucket المحادثات
--
-- الحارس بيتحط على كل إدخال في الـbucket، عشان مسار الرفع في التطبيق
-- ممكن يتخطى الواجهة (إعادة محاولة من الطابور) — السياسة بتمنعه في
-- أي حال.
drop policy if exists chat_media_active_account on storage.objects;
create policy chat_media_active_account
  on storage.objects as restrictive
  for insert to authenticated
  with check (
    bucket_id <> 'chat-media' or public.account_can_send()
  );

-- ٤) دور المستخدم الحالي — الواجهة بتفرّق بين مالك ومشرف
--
-- القراءة من app_admins بصلاحية definer، والرد نص واحد بس (أو null).
-- الواجهة بتستخدمه إنها تقفل «إعدادات عن بعد» للمشرف وتقول السبب؛
-- والسيرفر أصلًا بيرفض الكتابة لغير المالك في admin_remote_config_set.
create or replace function public.admin_my_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select a.role
    from public.app_admins a
   where a.user_id = auth.uid();
$$;

comment on function public.admin_my_role() is
  'دور المستخدم الحالي: owner / admin / moderator، أو null لو مش من الإدارة.';

revoke all on function public.admin_my_role() from public, anon;
grant execute on function public.admin_my_role() to authenticated;

commit;

-- التحقق بعد التطبيق:
--   -- من حساب محظور: إنشاء محادثة
--   insert into public.chats (type, created_by) values ('group', auth.uid());
--                                              -- new row violates row-level security policy
--   -- رفع ميديا: نفس الرفض من سياسة chat_media_active_account
--   -- الدور
--   select public.admin_my_role();             -- owner / admin / moderator

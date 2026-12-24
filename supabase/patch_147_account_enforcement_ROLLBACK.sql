-- ============================================================
--  patch_147_account_enforcement_ROLLBACK.sql
--  رجوع حراس الحظر على الكتابة (patch_147).
-- ============================================================

begin;

drop policy if exists chats_active_account on public.chats;
drop policy if exists chat_media_active_account on storage.objects;

do $$
begin
  if to_regclass('public.invites') is not null then
    execute 'drop policy if exists invites_active_account on public.invites';
  end if;
end $$;

drop function if exists public.admin_my_role();

commit;

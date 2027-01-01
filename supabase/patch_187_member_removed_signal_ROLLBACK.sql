-- ============================================================
-- patch_187_member_removed_signal_ROLLBACK.sql
-- رجوع patch_187: دالة `tg_member_removed` ترجع لنسخة patch_017 بالحرف.
-- (التريجر نفسه مش بيتلمس — الباتش مغيرش التريجر، غيّر جسم الدالة بس.)
-- ============================================================

begin;

create or replace function public.tg_member_removed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    perform realtime.send(
      jsonb_build_object('event', 'member_removed', 'user_id', old.user_id),
      'member_removed',
      'chat:' || old.chat_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_member_removed() from public, anon, authenticated;

commit;

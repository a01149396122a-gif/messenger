-- rollback: patch_137_privacy_default_disappearing_grant_ROLLBACK.sql
-- بيرجّع الصلاحية زي ما كانت (الحفظ هيفشل تاني لحد ما يتطبّق تاني).

begin;

do $$
begin
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name = 'privacy_settings'
       and column_name = 'default_disappearing_seconds'
  ) then
    revoke update (default_disappearing_seconds)
      on public.privacy_settings from authenticated;
  end if;
end;
$$;

commit;

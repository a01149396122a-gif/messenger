-- تراجع patch_161: بيرجّع النافذة ساعة، وبيمسح العمود والدوال الجديدة.
begin;

update public.app_remote_config
   set payload = jsonb_set(payload, '{limits,delete_everyone_seconds}', '3600'::jsonb, true)
 where config_key = 'global';

drop function if exists public.server_now();
drop function if exists public.message_media_path(uuid);

alter table public.messages drop column if exists delete_everyone_until;

commit;

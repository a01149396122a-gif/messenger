-- patch_022_chat_media_hardening.sql
-- Item 4 of the audit.
-- chat-media had allowed_mime_types = null after the file/voice migration, so any content
-- type was accepted: html, svg, apk, executables. This restores an allowlist that covers
-- what the app actually sends (images, voice notes, and documents) and blocks active content.
-- It also adds the missing delete path and an orphan cleanup function.

begin;

update storage.buckets
   set file_size_limit = 10485760,
       allowed_mime_types = array[
         'image/jpeg','image/png','image/webp',
         'audio/mp4','audio/aac','audio/ogg','audio/mpeg',
         'application/pdf',
         'application/msword',
         'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
         'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
         'text/plain'
       ]
 where id = 'chat-media';

-- delete: only the uploader, only inside their own folder, only in a chat they can write to
drop policy if exists chat_media_delete on storage.objects;
create policy chat_media_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'chat-media'
    and array_length(storage.foldername(name), 1) = 2
    and (storage.foldername(name))[2] = (select auth.uid())::text
    and exists (
      select 1 from public.chat_members cm
       where cm.chat_id::text = (storage.foldername(name))[1]
         and cm.user_id = (select auth.uid())
         and public.chat_can_write(cm.chat_id)
    )
  );

-- orphans: objects in a chat folder that no live message points at, older than a day.
-- Path convention is <chat_id>/<user_id>/<file>, and the message keeps the path in its
-- metadata under 'path' (or in content for older rows), so both are checked.
create or replace function public.cleanup_orphan_media(p_older_than interval default '1 day')
returns integer
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
declare
  v_deleted integer := 0;
  r record;
begin
  if not public.is_allowed((select auth.uid())) then
    raise exception 'invite_required';
  end if;

  for r in
    select o.id, o.name
      from storage.objects o
     where o.bucket_id = 'chat-media'
       and o.created_at < now() - p_older_than
       and not exists (
             select 1 from public.messages m
              where m.chat_id::text = (storage.foldername(o.name))[1]
                and m.deleted_at is null
                and (m.metadata ->> 'path' = o.name or m.content like '%%' || o.name || '%%')
           )
  loop
    delete from storage.objects where id = r.id;
    v_deleted := v_deleted + 1;
  end loop;

  return v_deleted;
end;
$$;

revoke execute on function public.cleanup_orphan_media(interval) from public, anon;
grant  execute on function public.cleanup_orphan_media(interval) to authenticated;

commit;

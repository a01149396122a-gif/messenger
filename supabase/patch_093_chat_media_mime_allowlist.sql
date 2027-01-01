-- patch_093_chat_media_mime_allowlist.sql
-- The chat-media bucket currently accepts any content type (allowed_mime_types = null) and a
-- 150 MB limit. patch_022 set an allowlist, a later video change cleared it. This restores an
-- allowlist that covers everything the app actually sends, including video, and blocks active
-- content (html, svg, javascript, executables).
--
-- The size limit stays at 150 MB: video messages need it.

begin;

update storage.buckets
   set allowed_mime_types = array[
         'image/jpeg','image/png','image/webp',
         'audio/mp4','audio/aac','audio/ogg','audio/mpeg',
         'video/mp4','video/webm','video/quicktime','video/x-m4v',
         'application/pdf',
         'application/msword',
         'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
         'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
         'text/plain'
       ]
 where id = 'chat-media';

commit;

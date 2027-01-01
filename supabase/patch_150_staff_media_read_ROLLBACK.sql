-- rollback: patch_150_staff_media_read.sql
drop policy if exists chat_media_select_staff on storage.objects;

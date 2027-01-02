-- patch_211_clamp_read_seq_ROLLBACK.sql
-- بيرجّع `last_read_seq` للقيم اللي اتسجلت في `_patch_211_backup`.
begin;
update public.chat_members cm
   set last_read_seq = b.old_read
  from public._patch_211_backup b
 where b.chat_id = cm.chat_id
   and b.user_id = cm.user_id;
commit;

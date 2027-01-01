-- rollback لـ patch_171: رجّع السلوك القديم (مفيش إشارة عند إضافة عضو).
begin;
drop trigger if exists chat_members_broadcast on public.chat_members;
drop function if exists public.tg_broadcast_chat_member();
commit;

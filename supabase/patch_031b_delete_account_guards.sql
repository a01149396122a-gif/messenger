-- patch_031b_delete_account_guards.sql
-- Applied 2026-12-20 16:25 EET, immediately after patch_031.
--
-- Without this, patch_031 alone does not work: the ON DELETE SET NULL action fires an
-- internal UPDATE on messages, and the two guards below rejected it, so deleting a user
-- failed with 42501 from tg_guard_immutable_message. Found by deleting a real user.
--
-- Both guards now let that one internal update through: sender_id cleared, nothing else
-- changed, and only when it arrives from a foreign key action (pg_trigger_depth() > 1).
-- A client UPDATE runs at depth 1, so the app cannot reach this branch.

begin;

create or replace function public.tg_guard_immutable_message()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
 if pg_trigger_depth() > 1 and new.sender_id is null and old.sender_id is not null then
   return new;
 end if;

 if new.chat_id is distinct from old.chat_id
 or new.sender_id is distinct from old.sender_id
 or new.seq is distinct from old.seq
 or new.reply_to is distinct from old.reply_to
 or new.client_msg_id is distinct from old.client_msg_id then
 raise exception 'chat_id / sender_id / seq / reply_to / client_msg_id مش قابلين للتعديل'
 using errcode = '42501';
 end if;

 return new;
end;
$$;

create or replace function public.tg_guard_message_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
 v_me uuid := (select auth.uid());
begin
 if pg_trigger_depth() > 1 and new.sender_id is null and old.sender_id is not null then
   return new;
 end if;

 if new.id <> old.id
 or new.chat_id <> old.chat_id
 or new.sender_id <> old.sender_id
 or new.seq <> old.seq
 or new.created_at <> old.created_at
 or new.type <> old.type then
 raise exception 'immutable column';
 end if;

 if old.deleted_at is not null then
 raise exception 'message already deleted';
 end if;

 if new.content is distinct from old.content then
 if v_me is not null and old.sender_id <> v_me then
 raise exception 'only the author can edit';
 end if;
 new.edited_at := now();
 else
 new.edited_at := old.edited_at;
 end if;

 if new.deleted_at is not null then
 new.deleted_at := now();
 new.content := '—';
 new.metadata := '{}'::jsonb;
 new.edited_at := old.edited_at;
 end if;

 if new.content is distinct from old.content or new.deleted_at is not null then
 update public.chats
 set last_message_text = case
 when new.deleted_at is not null then 'رسالة محذوفة'
 else left(new.content, 140)
 end
 where id = new.chat_id and seq = new.seq;
 end if;

 return new;
end;
$$;

commit;

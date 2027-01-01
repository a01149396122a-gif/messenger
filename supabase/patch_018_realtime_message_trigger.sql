-- patch_018b_realtime_message_trigger_fixed.sql
-- patch_018 as sent could not run: an INSERT trigger's WHEN clause cannot reference OLD,
--   ERROR 42P17: INSERT trigger's WHEN condition cannot reference OLD values
-- Same intent, split in two triggers so the INSERT branch has no WHEN clause:
--   * every insert broadcasts
--   * an update broadcasts only when content or deleted_at actually changes
-- The function body is unchanged from patch_017/018 (guarded realtime.send).

begin;

create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id', new.chat_id,
        'seq', new.seq,
        'event', tg_op
      ),
      'message_changed',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_broadcast_message() from public, anon, authenticated;

drop trigger if exists messages_broadcast on public.messages;
drop trigger if exists messages_broadcast_insert on public.messages;
drop trigger if exists messages_broadcast_update on public.messages;

create trigger messages_broadcast_insert
  after insert on public.messages
  for each row
  execute function public.tg_broadcast_message();

create trigger messages_broadcast_update
  after update on public.messages
  for each row
  when (
    new.content    is distinct from old.content
    or new.deleted_at is distinct from old.deleted_at
  )
  execute function public.tg_broadcast_message();

commit;

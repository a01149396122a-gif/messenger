-- تراجع patch_089: البث يرجع رقم الإشارة ونوعها بس (بدون payload).
begin;

create or replace function public.tg_broadcast_call_signal()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_chat uuid;
begin
  select c.chat_id into v_chat from public.call_sessions c where c.id = new.call_id;
  if v_chat is null then
    return null;
  end if;
  begin
    perform realtime.send(
      jsonb_build_object(
        'call_id',   new.call_id,
        'signal_id', new.id,
        'kind',      new.kind,
        'from_user', new.from_user
      ),
      'call_signal',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_broadcast_call_signal() from public, anon, authenticated;

commit;

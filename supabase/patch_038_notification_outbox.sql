-- patch_038_notification_outbox.sql
--
-- Push notifications stop going out from the message trigger directly. The trigger now
-- writes one row per recipient into notification_outbox, and a cron dispatcher posts them
-- with retries.
--
-- Idempotency: unique (message_id, user_id), so a replayed trigger or a retry cannot send
-- the same notification twice.
--
-- STATUS: already applied in production on 2026-12-20 (the table, both functions and the
-- every-minute cron job are live). This file is here so the repo can reproduce the server.
-- Do not apply it again blindly: everything below is CREATE OR REPLACE / IF NOT EXISTS,
-- but the cron.schedule at the end will fail with "job already exists" if the job is
-- already there under the same name — that failure is harmless.

begin;

create table if not exists public.notification_outbox (
  id              bigserial primary key,
  message_id      uuid not null references public.messages(id) on delete cascade,
  user_id         uuid not null references auth.users(id) on delete cascade,
  chat_id         uuid not null references public.chats(id) on delete cascade,
  attempts        int not null default 0,
  status          text not null default 'pending',   -- pending | sent | failed
  next_attempt_at timestamptz not null default now(),
  request_id      bigint,
  last_error      text,
  created_at      timestamptz not null default now(),
  sent_at         timestamptz,
  unique (message_id, user_id)
);
create index if not exists notification_outbox_due_idx
  on public.notification_outbox (next_attempt_at) where status = 'pending';

alter table public.notification_outbox enable row level security;
revoke all on public.notification_outbox from anon, authenticated;

-- The trigger only enqueues. Same eligibility rules as before: not the sender, not muted,
-- not seen in the last two minutes, and has a device token.
create or replace function public.tg_push_on_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.deleted_at is not null or new.type = 'system' then
    return new;
  end if;

  insert into public.notification_outbox (message_id, user_id, chat_id)
  select new.id, cm.user_id, new.chat_id
    from public.chat_members cm
    join public.device_tokens dt on dt.user_id = cm.user_id
    left join public.profiles p on p.id = cm.user_id
   where cm.chat_id = new.chat_id
     and cm.user_id <> new.sender_id
     and (cm.muted_until is null or cm.muted_until < now())
     and (p.last_seen_at is null or p.last_seen_at < now() - interval '2 minutes')
  on conflict (message_id, user_id) do nothing;

  return new;
end;
$$;

-- Posts everything that is due and records the net.http_post request id so the checker can
-- tell a timeout from a delivery.
create or replace function public.dispatch_notification_outbox(p_limit int default 50)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  cfg private.push_config;
  r record;
  v_req bigint;
  v_n int := 0;
begin
  select * into cfg from private.push_config where id;
  if cfg.url is null or cfg.url = '' or position('PUT_PROJECT_REF' in cfg.url) > 0
     or cfg.secret is null or char_length(cfg.secret) < 24 then
    return 0;
  end if;

  for r in
    select * from public.notification_outbox
     where status = 'pending' and next_attempt_at <= now()
     order by next_attempt_at
     limit least(coalesce(p_limit, 50), 200)
     for update skip locked
  loop
    select net.http_post(
      url := cfg.url,
      headers := jsonb_strip_nulls(jsonb_build_object(
        'Content-Type', 'application/json',
        'x-webhook-secret', cfg.secret,
        'apikey', cfg.apikey,
        'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end)),
      body := jsonb_build_object('type','INSERT','table','messages',
                                 'message_id', r.message_id, 'user_id', r.user_id),
      timeout_milliseconds := 5000
    ) into v_req;

    update public.notification_outbox
       set attempts = attempts + 1, request_id = v_req, sent_at = now(),
           next_attempt_at = now() + (interval '1 minute' * power(2, least(attempts + 1, 6)))
     where id = r.id;
    v_n := v_n + 1;
  end loop;

  return v_n;
end;
$$;

-- Re-queue anything that went out but was never answered, or answered with an error.
-- Backoff: 2^attempts minutes (capped at 64). After 5 attempts the row is 'failed'.
create or replace function public.check_notification_outbox()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare v_n int := 0;
begin
  with failed as (
    select o.id, r.status_code, r.error_msg
      from public.notification_outbox o
      left join net._http_response r on r.id = o.request_id
     where o.status = 'pending'
       and o.request_id is not null
       and (
         (r.id is not null and (r.status_code is null or r.status_code >= 400))
         or (r.id is null and o.sent_at < now() - interval '5 minutes')
       )
  ), upd as (
    update public.notification_outbox o
       set status = case when o.attempts >= 5 then 'failed' else 'pending' end,
           last_error = coalesce(f.status_code::text || ' ' || f.error_msg, 'no response'),
           request_id = null
      from failed f
     where o.id = f.id
    returning o.id
  )
  select count(*) into v_n from upd;

  update public.notification_outbox
     set status = 'sent'
   where status = 'pending' and request_id is not null
     and exists (select 1 from net._http_response r
                  where r.id = notification_outbox.request_id
                    and r.status_code between 200 and 299);

  return v_n;
end;
$$;

revoke execute on function public.dispatch_notification_outbox(int) from public, anon, authenticated;
revoke execute on function public.check_notification_outbox() from public, anon, authenticated;
grant execute on function public.dispatch_notification_outbox(int) to service_role;
grant execute on function public.check_notification_outbox() to service_role;

commit;

-- The every-minute job (already live in production). pg_cron runs both functions: dispatch
-- posts what is due, check settles what came back and re-queues the failures.
-- select cron.schedule(
--   'notification_outbox',
--   '* * * * *',
--   $$select public.dispatch_notification_outbox(50); select public.check_notification_outbox();$$
-- );

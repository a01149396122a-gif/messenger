create or replace function private.keepalive_ping()
returns bigint
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_req  bigint;
  v_key  text;
  v_base text;
begin
  insert into private.keepalive_checks (source, last_ping, pings)
  values ('pg_cron', now(), 1)
  on conflict (source) do update
    set last_ping = now(),
        pings = private.keepalive_checks.pings + 1;

  select coalesce(apikey, ''), coalesce(url, '')
    into v_key, v_base
    from private.push_config
   where id;

  v_base := regexp_replace(coalesce(v_base, ''), '/functions/v1/.*$', '');

  if v_key <> '' and v_base <> '' and position('PUT_PROJECT_REF' in v_base) = 0 then
    select net.http_post(
      url := v_base || '/rest/v1/rpc/username_available',
      headers := jsonb_build_object('apikey', v_key, 'Content-Type', 'application/json'),
      body := '{"p_username":"keepalive_probe"}'::jsonb,
      timeout_milliseconds := 8000
    ) into v_req;

    perform net.http_get(
      url := v_base || '/auth/v1/health',
      headers := jsonb_build_object('apikey', v_key),
      timeout_milliseconds := 8000
    );
  end if;

  return v_req;
end $$;

CREATE OR REPLACE FUNCTION private.keepalive_ping()
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_req bigint;
begin
  select net.http_get(
    url := 'https://mgfjceiordojeptwtspy.supabase.co/auth/v1/health',
    headers := jsonb_build_object('apikey', coalesce((select apikey from private.push_config where id), '')),
    timeout_milliseconds := 8000
  ) into v_req;
  return v_req;
end; $function$
;
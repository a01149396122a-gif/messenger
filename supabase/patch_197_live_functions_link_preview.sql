-- patch_197_live_functions_link_preview.sql
-- دوال معاينة الروابط
--
-- كانت **لايف بس** ومش معرّفة في الريبو: بناء من الفرع كان بيفقدها بهدوء.
-- النص منسوخ من pg_get_functiondef على القاعدة اللايف يوم ٢٠٢٧-٠١-٠١ (بنيته
-- كاملة، الأسطر زي ما هي)، والصلاحيات من proacl الحقيقي.
-- ⚠️ تتسجل في schema_migrations زي أي patch تاني.
--
-- الترتيب مهم: الدوال دي بتعتمد على جداول/دوال من patches أقدم (patch_001 وما بعده).

-- ---------- get_link_preview ----------
CREATE OR REPLACE FUNCTION public.get_link_preview(p_url text)
 RETURNS TABLE(url text, title text, description text, image text, site_name text, fetched_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_hash text := public.link_preview_hash(p_url);
begin
 if (select auth.uid()) is null then
 raise exception 'not signed in';
 end if;
 if v_hash is null then
 return;
 end if;
 return query
 select l.url, l.title, l.description, l.image, l.site_name, l.fetched_at
 from public.link_previews l
 where l.url_hash = v_hash
 limit 1;
end;
$function$;
revoke all on function public.get_link_preview(p_url text) from public, anon, authenticated;
grant execute on function public.get_link_preview(p_url text) to authenticated;

-- ---------- link_preview_hash ----------
CREATE OR REPLACE FUNCTION public.link_preview_hash(p_url text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
 select encode(sha256(convert_to(public.link_preview_key(p_url), 'UTF8')), 'hex');
$function$;
revoke all on function public.link_preview_hash(p_url text) from public, anon, authenticated;

-- ---------- link_preview_key ----------
CREATE OR REPLACE FUNCTION public.link_preview_key(p_url text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v text;
 v_scheme text;
 v_rest text;
 v_host text;
 v_path text;
 v_query text;
 v_pos int;
begin
 v := btrim(coalesce(p_url, ''));
 if v = '' or length(v) > 2048 then
 return null;
 end if;

 v_pos := position('://' in v);
 if v_pos = 0 then
 return null;
 end if;

 v_scheme := lower(substr(v, 1, v_pos - 1));
 if v_scheme not in ('http', 'https') then
 return null;
 end if;
 v_rest := substr(v, v_pos + 3);

 v_pos := position('#' in v_rest);
 if v_pos > 0 then
 v_rest := substr(v_rest, 1, v_pos - 1);
 end if;

 v_pos := position('?' in v_rest);
 if v_pos > 0 then
 v_query := substr(v_rest, v_pos);
 v_rest := substr(v_rest, 1, v_pos - 1);
 else
 v_query := '';
 end if;

 v_pos := position('/' in v_rest);
 if v_pos > 0 then
 v_host := lower(substr(v_rest, 1, v_pos - 1));
 v_path := substr(v_rest, v_pos);
 else
 v_host := lower(v_rest);
 v_path := '';
 end if;

 if v_host = '' or position('@' in v_host) > 0 then
 return null;
 end if;

 if v_scheme = 'http' and right(v_host, 3) = ':80' then
 v_host := left(v_host, length(v_host) - 3);
 elsif v_scheme = 'https' and right(v_host, 4) = ':443' then
 v_host := left(v_host, length(v_host) - 4);
 end if;

 if v_path = '' then
 v_path := '/';
 end if;

 if length(v_path) > 1 and right(v_path, 1) = '/' then
 v_path := left(v_path, length(v_path) - 1);
 end if;

 return v_scheme || '://' || v_host || v_path || v_query;
end;
$function$;
revoke all on function public.link_preview_key(p_url text) from public, anon, authenticated;

-- Read-only post-migration checks. Functional cases use the disposable fixture
-- in tools/test_settings_postgres.py, not existing accounts.
select test, ok from (values
 ('raw last seen closed', not has_column_privilege('authenticated', 'public.profiles', 'last_seen_at', 'SELECT')),
 ('raw avatar closed', not has_column_privilege('authenticated', 'public.profiles', 'avatar_url', 'SELECT')),
 ('raw about closed', not has_column_privilege('authenticated', 'public.profiles', 'about', 'SELECT')),
 ('raw receipts closed', not has_column_privilege('authenticated', 'public.chat_members', 'last_read_seq', 'SELECT')),
 ('raw receipts write closed', not has_column_privilege('authenticated', 'public.chat_members', 'last_read_seq', 'UPDATE')),
 ('safe profile id readable', has_column_privilege('authenticated', 'public.profiles', 'id', 'SELECT')),
 ('settings RLS', (select relrowsecurity from pg_class where oid = 'public.privacy_settings'::regclass)),
 ('contacts RLS', (select relrowsecurity from pg_class where oid = 'public.privacy_contacts'::regclass)),
 ('owner cursor table RLS', (select relrowsecurity from pg_class where oid = 'private.settings_read_progress'::regclass)),
 ('chat_list still security invoker', coalesce((select 'security_invoker=true' = any(reloptions)
    from pg_class where oid = 'public.chat_list'::regclass),false)),
 ('settings rows available', not exists (select 1 from public.profiles p where not exists
    (select 1 from public.privacy_settings s where s.user_id=p.id)))
) as checks(test, ok);

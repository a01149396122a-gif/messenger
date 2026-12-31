-- تدقيق RLS على القاعدة الحقيقية — قراءة فقط.
-- الحساب: backup_ro (select فقط، متحقق: create table مرفوضة).
-- مفيش أي كتابة هنا. مفيش DDL. مفيش تعديل على أي صف.

-- ١) كل جداول public: RLS مفعّلة؟ وكم سياسة عليها؟
select c.relname                                as table_name,
       c.relrowsecurity                         as rls_enabled,
       c.relforcerowsecurity                    as rls_forced,
       (select count(*) from pg_policies p
         where p.schemaname = 'public'
           and p.tablename  = c.relname)        as policy_count
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind = 'r'
 order by policy_count asc, c.relname asc;

-- ٢) جداول من غير RLS خالص (الخطر الأعلى) — لازم ترجع فاضية.
select c.relname as table_without_rls
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity;

-- ٣) سياسات جدول معيّن (استبدل الاسم).
select policyname, cmd, roles, qual, with_check
  from pg_policies
 where schemaname = 'public' and tablename = 'messages';

-- ٤) الدالة اللي بترجّع ٤٠١: موجودة؟ security definer؟ ومين مسموح له ينفّذها؟
select p.proname                                as function_name,
       pg_get_function_identity_arguments(p.oid) as args,
       p.prosecdef                              as security_definer,
       p.proacl                                 as acl
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('my_account_state', 'boot_extras');

-- ٥) مين بيقدر ينفّذ my_account_state دلوقتي.
select has_function_privilege('anon',          'public.my_account_state', 'execute') as anon_can_execute,
       has_function_privilege('authenticated', 'public.my_account_state', 'execute') as auth_can_execute;

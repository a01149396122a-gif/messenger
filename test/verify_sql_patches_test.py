#!/usr/bin/env python3
"""اختبار لحارس SQL (`scripts/verify_sql_patches.py`).

ليه: قاعدة `search_path` اتصلحت مرتين في نفس اليوم، وكل مرة كان الخطأ في
الفحص نفسه مش في الباتش:
  · كان بيقبل `=` بس، فـ`SET search_path TO ''` (اللي `pg_get_functiondef`
    بيطلعه) كان بيتقرا «مفيش search_path».
  · وكان بيدوّر على كلمة `SECURITY DEFINER` في **التعليقات** كمان، فملف
    مفيهوش ولا دالة (patch_204) فشل.
الحالات تحت بتقفل الاتنين دول، وبتقفل الشرطين اللي **لازم** يفشلوا.
"""
import importlib.util
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('vsp', ROOT / 'scripts' / 'verify_sql_patches.py')
vsp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vsp)

TABLES = {'messages', 'chats'}
fails = []


def check(name, cond):
    print(('  ok  ' if cond else '  FAIL') + ' ' + name)
    if not cond:
        fails.append(name)


def scan(sql):
    """نفس اللي الحارس بيعمله: شيل التعليقات، وبعدين افحص."""
    code = vsp.COMMENT_RE.sub(' ', sql)
    sd = bool(vsp.SECURITY_DEFINER_RE.search(code))
    sp = bool(vsp.SEARCH_PATH_RE.search(code))
    empty = bool(vsp.EMPTY_SEARCH_PATH_RE.search(code))
    unq = vsp.unqualified_refs(code, TABLES) if sd else set()
    return sd, sp, empty, unq


print('١) صيغ search_path اللي كانت بتفشل غلط')
sd, sp, empty, unq = scan(
    "create function public.f() returns int language sql security definer "
    "set search_path to '' as $$ select 1 $$;")
check('TO \'\' بيتقرا search_path', sd and sp and empty)

sd, sp, empty, _ = scan(
    "create function public.f() returns int language plpgsql security definer "
    "set search_path = public, pg_temp as $$ begin return 1; end $$;")
check('public, pg_temp بيتقرا search_path (مش فاضي)', sd and sp and not empty)

sd, sp, empty, _ = scan(
    "create function public.f() returns int language plpgsql security definer "
    "set search_path = 'public', 'pg_temp' as $$ begin return 1; end $$;")
check('بالـquotes كمان', sd and sp and not empty)

print('٢) اللي لازم يفشل فعلًا')
sd, sp, _, _ = scan(
    "create function public.f() returns int language sql security definer as $$ select 1 $$;")
check('من غير أي search_path = فشل', sd and not sp)

sd, _, _, unq = scan(
    "create function public.f() returns int language sql security definer "
    "set search_path to 'public' as $$ select count(*) from messages $$;")
check('مرجع جدول غير مؤهّل = فشل', 'messages' in unq)

sd, _, _, unq = scan(
    "create function public.f() returns int language sql security definer "
    "set search_path to 'public' as $$ select count(*) from public.messages $$;")
check('public.messages مؤهّل = عدّي', sd and not unq)

print('٣) إيجابيات كاذبة كانت بتفشّل ملفات سليمة')
sd, sp, _, _ = scan(
    "-- الدوال دي مش security definer خالص\nrevoke execute on function public.f() from public;")
check('ذكر الكلمة في تعليق مش فشل', not sd and not sp)

sd, _, _, unq = scan(
    "create function public.f() returns int language plpgsql security definer "
    "set search_path = public, pg_temp as $$ begin revoke all on function public.g() from public, anon; return 1; end $$;")
check('from public, anon مش مرجع جدول', not unq)

sd, _, _, unq = scan(
    "create function public.f() returns int language sql security definer "
    "set search_path = public, pg_temp as $$ with walk as (select 1 as x) "
    "select x from walk $$;")
check('اسم CTE مش مرجع جدول', not unq)

print()
if fails:
    print(f'FAIL: {len(fails)} حالة: ' + ' · '.join(fails))
    sys.exit(1)
print('OK: كل حالات حارس SQL تمام.')

-- ============================================================
-- قالب فحص RLS بـ٣ مستخدمين (مالك / عضو / غريب) + anon.
-- قالب فقط: مفيش استدعاء تلقائي ليه، ومش بيتشغّل على الإنتاج.
-- ============================================================
--
-- إزاي تستخدمه:
--   1) انسخ الملف برّه مجلد templates، سمّيه مثلًا /tmp/rls_check.sql.
--   2) استبدل <OWNER_UUID> و<MEMBER_UUID> و<STRANGER_UUID> بحسابات تجريبية
--      حقيقية على Staging (مش أرقام من الإنتاج).
--   3) استبدل public.<your_rpc> و<..._ARGS> بالدالة والوسائط اللي بتتفحص.
--   4) شغّله في SQL Editor على Staging. كله جوّه begin/rollback، فمفيش
--      تغيير بيثبت في القاعدة.
--
-- الشرط اللي لازم يعدّي: المالك والعضو يشوفوا اللي ليهم، الغريب يترفض
-- (false/فاضي أو 42501)، و anon يترفض تمامًا. أي STRANGER_WAS_ALLOWED أو
-- ANON_WAS_ALLOWED معناه الباتش مرفوض مش إنه محتاج تعديل بسيط.
begin;

-- 1) المالك (Owner)
set local role authenticated;
select set_config(
  'request.jwt.claims',
  json_build_object('sub', '<OWNER_UUID>', 'role', 'authenticated')::text,
  true
);
select 'OWNER_CHECK' as step, public.<your_rpc>(<OWNER_ARGS>) as result;

-- 2) العضو (Member)
select set_config(
  'request.jwt.claims',
  json_build_object('sub', '<MEMBER_UUID>', 'role', 'authenticated')::text,
  true
);
select 'MEMBER_CHECK' as step, public.<your_rpc>(<MEMBER_ARGS>) as result;

-- 3) الغريب (Stranger) — لازم يرجّع false/فاضي أو يرمي 42501
do $$
begin
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', '<STRANGER_UUID>', 'role', 'authenticated')::text,
    true
  );
  begin
    perform public.<your_rpc>(<STRANGER_ARGS>);
    raise exception 'STRANGER_WAS_ALLOWED';
  exception
    when insufficient_privilege then
      raise notice 'OK: stranger blocked with 42501';
    when others then
      if sqlerrm = 'STRANGER_WAS_ALLOWED' then
        raise;
      end if;
      raise notice 'OK: stranger blocked with % (%)', sqlstate, sqlerrm;
  end;
end $$;

-- 4) anon — لازم يُرفض تمامًا
reset role;
set local role anon;
do $$
begin
  begin
    perform public.<your_rpc>(<STRANGER_ARGS>);
    raise exception 'ANON_WAS_ALLOWED';
  exception
    when insufficient_privilege then
      raise notice 'OK: anon blocked with 42501';
  end;
end $$;

rollback;

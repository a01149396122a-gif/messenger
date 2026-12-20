-- patch_042_cleanup_orphan_media_scope.sql
-- إصلاح ثغرة: cleanup_orphan_media كانت بتمسح ميديا كل المحادثات لأي مستخدم مسجل.
--
-- اللي بيتغيّر:
--   1. الحذف بقى على مجلد المستدعي بس: (foldername(name))[2] = auth.uid()،
--      ولازم يكون عضو وعنده صلاحية كتابة في المحادثة اللي في المسار.
--   2. العمر الأدنى ثابت جوه الدالة (يوم) — p_older_than بيتقصّر عليه ومش
--      بيقدر ينزّله تحت يوم.
--   3. كل نداء بيحذف 200 أوبجكت كحد أقصى (مفيش مسح كامل في طلب واحد).
--   4. التنضيف العام (اللي بيشمل ميديا حسابات اتحذفت) اتنقل لدالة خاصة
--      private.cleanup_orphan_media_all للـ service_role/cron بس.
--
-- اللي ممكن يتأثر:
--   - أي كود/جوب بينادي cleanup_orphan_media من حساب مستخدم عادي وكان
--     معتمد إنه ينضّف كل المحادثات: مش هيحصل تاني (وده المقصود).
--   - التنضيف الدوري العام لازم يتظبط على service_role:
--       select private.cleanup_orphan_media_all('1 day');
--
-- التحقق بعد التطبيق:
--   -- 1) من حساب A: بيرجّع عدد أوبجكتاته اليتيمة بس
--   select public.cleanup_orphan_media('0 seconds');
--   -- 2) من حساب B: مش بيمسح أوبجكتس A (بيرجّع 0)
--   select public.cleanup_orphan_media('0 seconds');
--   -- 3) من حساب عادي: الدالة الخاصة مرفوضة
--   select private.cleanup_orphan_media_all('1 day');   -- لازم permission denied

begin;

create or replace function public.cleanup_orphan_media(p_older_than interval default '1 day')
returns integer
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_age     interval := greatest(coalesce(p_older_than, interval '1 day'), interval '1 day');
  v_deleted integer := 0;
  r record;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(v_me) then raise exception 'invite_required'; end if;

  for r in
    select o.id, o.name
      from storage.objects o
     where o.bucket_id = 'chat-media'
       and o.created_at < now() - v_age
       -- مجلد المستدعي بس: <chat_id>/<user_id>/<file>
       and array_length(storage.foldername(o.name), 1) = 2
       and (storage.foldername(o.name))[2] = v_me::text
       and exists (
             select 1
               from public.chat_members cm
              where cm.chat_id::text = (storage.foldername(o.name))[1]
                and cm.user_id = v_me
                and public.chat_can_write(cm.chat_id)
           )
       and not exists (
             select 1
               from public.messages m
              where m.chat_id::text = (storage.foldername(o.name))[1]
                and m.deleted_at is null
                and (m.metadata ->> 'path' = o.name or m.content like '%%' || o.name || '%%')
           )
     order by o.created_at
     limit 200
  loop
    delete from storage.objects where id = r.id;
    v_deleted := v_deleted + 1;
  end loop;

  return v_deleted;
end;
$$;

revoke execute on function public.cleanup_orphan_media(interval) from public, anon;
grant  execute on function public.cleanup_orphan_media(interval) to authenticated;

-- التنضيف العام: service_role/cron بس، بنفس منطق النسخة القديمة.
create or replace function private.cleanup_orphan_media_all(p_older_than interval default '1 day')
returns integer
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
declare
  v_age     interval := greatest(coalesce(p_older_than, interval '1 day'), interval '1 day');
  v_deleted integer := 0;
  r record;
begin
  for r in
    select o.id, o.name
      from storage.objects o
     where o.bucket_id = 'chat-media'
       and o.created_at < now() - v_age
       and array_length(storage.foldername(o.name), 1) = 2
       and not exists (
             select 1
               from public.messages m
              where m.chat_id::text = (storage.foldername(o.name))[1]
                and m.deleted_at is null
                and (m.metadata ->> 'path' = o.name or m.content like '%%' || o.name || '%%')
           )
     order by o.created_at
     limit 5000
  loop
    delete from storage.objects where id = r.id;
    v_deleted := v_deleted + 1;
  end loop;

  return v_deleted;
end;
$$;

revoke all on function private.cleanup_orphan_media_all(interval) from public, anon, authenticated;
grant execute on function private.cleanup_orphan_media_all(interval) to service_role;

commit;

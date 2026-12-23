-- patch_118_forwarded_media_retention.sql
--
-- المشكلة: الميديا اللي اتحوّلت لمحادثة تانية بتفضل بنفس المسار (patch_088)،
-- لكن كل مسارات الحذف كانت بتفترض إن المسار ملك الرسالة اللي في مجلده بس:
--
--   ١) private.purge_expired_messages (patch_086) بتحط مسار الرسالة المنتهية
--      في media_deletion_queue من غير ما تسأل إذا كان في رسالة تانية (نسخة
--      محوّلة) لسه عايشة وبتحمل نفس المسار. النتيجة: الرسالة الأصلية تختفي
--      بعد ٢٤ ساعة والميديا تتحذف من B2، والنسخة المحوّلة في المحادثة التانية
--      تفضل في الشات بمرفق مكسور — فقدان بيانات لمستخدم ما عملش حاجة.
--
--   ٢) cleanup_orphan_media وcleanup_orphan_media_all (patch_022/042) بيدوّروا
--      على الرسالة الحيّة جوه مجلد المحادثة اللي في المسار بس
--      (m.chat_id::text = foldername[1]). النسخة المحوّلة في محادثة تانية
--      مالهاش علاقة بالمجلد، فالمسار بيبان يتيم والملف بيتمسح في المسح اليومي
--      رغم إن فيه رسالة حيّة بتعرضه.
--
-- الإصلاح: شرط واحد في التلاتة — المسار بيتحذف بس لو مفيش أي رسالة حيّة في
-- أي محادثة بتحمله (metadata.path أو metadata.thumb). كمان الرسالة المنتهية
-- مش بتتحسب «حيّة»، عشان الرسالة المختفية ما تمسكش الميديا بتاعتها للأبد.
--
-- التكلفة: subquery على messages لكل أوبجكت/مسار. المسح اليومي ليه limit 5000.
-- تصحيح (2026-12-23): التعليق هنا كان بيقول إن فيه فهرس على
-- messages ((metadata ->> 'path')) من patch_023 — مش صحيح. القاعدة الحيّة
-- مفيهاش أي فهرس على التعبير ده (١٢ فهرس على الجدول، مفيش واحد فيهم بيذكر
-- metadata). patch_125_messages_media_path_index.sql بيضيفه، مع فهرس على
-- thumb. من غير الفهرس، كل إدخال (تريجر patch_117) وكل قراءة ميديا (سياسة
-- patch_088) بتدفع seq scan على messages.
--
-- آمن يتشغّل أكتر من مرة (create or replace). التراجع: إعادة تعريف الدوال
-- الثلاثة من patch_086 وpatch_042 زي ما هما.
--
-- ملاحظة: صفوف media_deletion_queue اللي اتكتبت قبل الباتش ده ممكن تكون
-- فيها مسار لسه مستخدم. media-delete في وضع السيرفر بيمسح المسار اللي بيوصله
-- من غير فحص، فالأفضل بعد التطبيق تنضيف الصفوف دي:
--   delete from public.media_deletion_queue q
--    where exists (select 1 from public.messages m
--                   where m.deleted_at is null
--                     and (m.expires_at is null or m.expires_at > now())
--                     and (m.metadata ->> 'path' = q.path or m.metadata ->> 'thumb' = q.path));
-- (مش جزء من الباتش: تشغيله قرار مالك القاعدة.)

begin;

create or replace function private.purge_expired_messages(p_limit integer default 500)
returns integer
language plpgsql
security definer
set search_path = 'private', 'public', 'pg_temp'
as $$
declare
  v_rows  jsonb;
  v_paths text[];
  v_count integer := 0;
  r       record;
begin
  -- ١) اللي انتهى فعلًا. now() هي نفس الساعة اللي RLS بتستخدمها، فمفيش
  --    لحظة بيمسح فيها صف لسه ظاهر لحد.
  with due as (
    select m.id, m.chat_id, m.expires_at
      from public.messages m
     where m.expires_at is not null
       and m.expires_at <= now()
     order by m.expires_at
     limit greatest(coalesce(p_limit, 500), 1)
     for update skip locked
  ), picked as (
    select d.id, d.chat_id,
           coalesce(
             nullif(m.metadata ->> 'path', ''),
             case when m.content ~ '^(chat|status|avatar)/' then m.content end
           ) as path
      from due d
      join public.messages m on m.id = d.id
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'chat_id', chat_id, 'path', path)), '[]'::jsonb),
         array_agg(distinct path) filter (where path is not null)
    into v_rows, v_paths
    from picked;

  if jsonb_array_length(v_rows) = 0 then
    return 0;
  end if;

  -- ٢) الميديا بتتحط في الطابور قبل الحذف، عشان الصف يختفي والملف يفضل
  --    معروف ومتتبع. مسار واحد = صف واحد.
  -- مسار لسه في رسالة حيّة (تحويل/نسخة في محادثة تانية) مايتحطش في الطابور:
  -- حذفه كان بيكسر الميديا في المحادثة التانية اللي الرسالة فيها لسه موجودة.
  if v_paths is not null and array_length(v_paths, 1) > 0 then
    insert into public.media_deletion_queue (path, chat_id, reason)
    select p.path, (array_agg(p.chat_id))[1], 'disappearing'
      from (
        select (e ->> 'chat_id')::uuid as chat_id, e ->> 'path' as path
          from jsonb_array_elements(v_rows) as e
         where e ->> 'path' is not null
      ) p
     where not exists (
             select 1
               from public.messages m2
              where m2.deleted_at is null
                and (m2.expires_at is null or m2.expires_at > now())
                and (m2.metadata ->> 'path' = p.path or m2.metadata ->> 'thumb' = p.path)
           )
     group by p.path
    on conflict (path) do nothing;
  end if;

  -- ٣) حذف صريح للصفوف.
  delete from public.messages
   where id in (select (e ->> 'id')::uuid from jsonb_array_elements(v_rows) as e);
  get diagnostics v_count = row_count;

  for r in
    select (e ->> 'chat_id')::uuid as chat_id,
           jsonb_agg((e ->> 'id')::uuid) as ids
      from jsonb_array_elements(v_rows) as e
     group by 1
  loop
    -- ٤) معاينة المحادثة كانت ممكن تكون نص رسالة اتمسحت.
    update public.chats c
       set last_message_text = coalesce((
             select left(m.content, 140)
               from public.messages m
              where m.chat_id = c.id
                and m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
              order by m.seq desc
              limit 1), ''),
           last_message_at = coalesce((
             select m.created_at
               from public.messages m
              where m.chat_id = c.id
                and m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
              order by m.seq desc
              limit 1), c.last_message_at)
     where c.id = r.chat_id;

    -- ٥) إبلاغ المحادثة المفتوحة بالمعرّفات، عشان البابل تختفي فورًا.
    --    معرّفات بس — مفيش نص ولا محتوى في الحمولة.
    perform realtime.send(
      jsonb_build_object('event', 'messages_expired', 'chat_id', r.chat_id, 'ids', r.ids),
      'messages_expired',
      'chat:' || r.chat_id::text,
      true
    );
  end loop;

  -- ٦) بلّغ media-delete بالملفات. لو النداء فشل، الصفوف تفضل في الطابور
  --    والجوب الجاي بيعيد.
  perform private.dispatch_media_deletions(200);

  return v_count;
end;
$$;

revoke all on function private.purge_expired_messages(integer) from public, anon, authenticated;
grant execute on function private.purge_expired_messages(integer) to service_role;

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
       -- أي رسالة حيّة في أي محادثة بتحمي المسار: الميديا المتحوّلة بتحمل مسار
       -- المحادثة الأصلية، فشرط «نفس مجلد المحادثة» كان بيخليها تبان يتيمة.
       and not exists (
             select 1
               from public.messages m
              where m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
                and (m.metadata ->> 'path' = o.name
                     or m.metadata ->> 'thumb' = o.name
                     or m.content like '%%' || o.name || '%%')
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
       -- أي رسالة حيّة في أي محادثة بتحمي المسار: الميديا المتحوّلة بتحمل مسار
       -- المحادثة الأصلية، فشرط «نفس مجلد المحادثة» كان بيخليها تبان يتيمة.
       and not exists (
             select 1
               from public.messages m
              where m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
                and (m.metadata ->> 'path' = o.name
                     or m.metadata ->> 'thumb' = o.name
                     or m.content like '%%' || o.name || '%%')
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

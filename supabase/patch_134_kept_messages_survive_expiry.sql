-- patch_134_kept_messages_survive_expiry.sql
--
-- «احتفظ بالرسالة» لازم يمنع الاختفاء — على السيرفر مش على الشاشة بس.
--
-- المشكلة اللي الباتش ده بيقفلها: جوب المسح (`private.purge_expired_messages`
-- من patch_086) كان بيحذف كل رسالة عدّى `expires_at` من غير ما يبص على
-- `public.message_stars`. يعني الرسالة اللي المستخدم داس عليها «احتفظ
-- بالرسالة» كانت بتتمسح من القاعدة بعد دقيقة، والاستثناء اللي في الكلاينت
-- (message_sync_state / local_message_store / chat_screen) كان بيحمي حاجة
-- مش موجودة أصلًا.
--
-- القرار: الرسالة المحفوظة **لأي عضو** في المحادثة ما بتتمسحش. السبب إن
-- الرسالة صف واحد مشترك (`public.messages`)، مفيش نسخة لكل مستخدم، فمفيش
-- طريقة تمسحها لواحد وتسيبها للتاني. يعني لو حد حفظها، بتفضل للكل —
-- وده أقرب سلوك لواتساب (المحفوظة بتفضل موجودة) وأسلم من مسح صامت.
--
-- الجدول اللي بيتقرا: public.message_stars (patch_013_clear_and_star.sql:73)
--   user_id, message_id, starred_at — والمفتاح الأساسي (user_id, message_id).
--
-- الرجوع: patch_134_kept_messages_survive_expiry_ROLLBACK.sql
-- ============================================================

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
  --
  --    الاستثناء الجديد: اللي عليه نجمة في message_stars ما بيدخلش في
  --    القايمة أصلًا — مش بيتأجل ولا بيتفلتر بعد الحذف، ببساطة مش «مستحق».
  with due as (
    select m.id, m.chat_id, m.expires_at
      from public.messages m
     where m.expires_at is not null
       and m.expires_at <= now()
       and not exists (
         select 1
           from public.message_stars ms
          where ms.message_id = m.id
       )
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
  if v_paths is not null and array_length(v_paths, 1) > 0 then
    insert into public.media_deletion_queue (path, chat_id, reason)
    select p.path, (array_agg(p.chat_id))[1], 'disappearing'
      from (
        select (e ->> 'chat_id')::uuid as chat_id, e ->> 'path' as path
          from jsonb_array_elements(v_rows) as e
         where e ->> 'path' is not null
      ) p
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

-- الجدولة موجودة من patch_086 (`messages-expiry-purge` كل دقيقة) وبتنده
-- نفس الدالة، فمفيش جدولة جديدة هنا.

-- ============================================================
-- التحقق بعد التطبيق (شغّله يدويًا، مش جزء من الباتش)
-- ============================================================
-- ١) رسالة عدّى وقتها وعليها نجمة لازم تفضل:
--    select count(*) from public.messages m
--      join public.message_stars s on s.message_id = m.id
--     where m.expires_at <= now();          -- المتوقع: نفس الرقم قبل وبعد
--
-- ٢) رسالة عدّى وقتها من غير نجمة لازم تتمسح:
--    select count(*) from public.messages
--     where expires_at <= now()
--       and id not in (select message_id from public.message_stars);
--    -- المتوقع: صفر بعد دقيقة من تطبيق الباتش

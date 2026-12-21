-- patch_083_pinned_presence_and_status_media.sql
-- إصلاح ٣ حاجات في القاعدة الحية (اتأكدنا منها بالقراءة من pg_proc يوم ٢١‎/١٢‎/٢٠٢٦):
--
--   ١) public.my_pinned_messages مش موجودة خالص. العميل بيناديها في
--      supabase_chat_repository.pinnedMessages، و PostgREST بيرد
--      PGRST202 («Could not find the function ... in the schema cache»).
--      السبب مش خطأ في النداء: الدالة مش متعملة. باقي الميزة موجود:
--      جدول pinned_messages (chat_id, message_id, pinned_by, pinned_at)،
--      سياسات pinned_read / pinned_insert / pinned_delete، وتريجر
--      pinned_broadcast -> tg_broadcast_pin اللي بيبعت 'message_pinned'
--      على قناة chat:<id>. patch_033 كان مكتوب عليه "NOT APPLIED" وده
--      اللي حصل فعلًا: الجدول والسياسات اتطبّقوا، والدالة لأ.
--
--   ٢) public.chat_presence مش موجودة برضه، وهي اللي client
--      lastSeenOf بيستخدمها لعرض «آخر ظهور». نفس الحكاية: patch_045
--      معرّفها، ومحصلش تطبيق.
--
--   ٣) public.cleanup_expired_statuses بتمسح صفوف الحالات المنتهية وملفاتها
--      من باكت سوبابيز بس. بعد ما الميديا اتنقلت لـ B2، بقى فيه مسار تاني
--      مسؤول عن B2: private.post_media_delete(bucket, paths) بيبعت
--      المسارات اللي بتبدأ status/ أو chat/ أو avatar/ لدالة media-cleanup
--      على السيرفر، وهي اللي بتحذف من B2 فعلًا.
--      المشكلة: الدالة دي بتتنادى على :17 كل ساعة، وبتشيل الصفوف فورًا،
--      فالـ sweep اللي بيشتغل على :37 (private.sweep_status_media(25))
--      بيدور على المسارات من الصفوف الحية ومش بيلاقيها. النتيجة إن ميديا
--      الحالة بتفضل على B2 لحد ما الـ sweep العام يلمّها كـ «يتيم» بعد
--      ٢٥ ساعة، ولو الـ sweep ده وقع لأي سبب بتفضل للأبد.
--      بعد الباتش: الدالة بتبعت المسارات لـ media-cleanup في نفس اللحظة
--      اللي بتشيل فيها الصفوف، فالملف بيتشال من B2 مع انتهاء الحالة
--      (والـ sweep بيفضل شبكة أمان، مش المسار الوحيد).
--
-- اللي ممكن يتأثر:
--   - my_pinned_messages: قراءة بس، مفيش أي تغيير في الجداول أو السياسات.
--     SECURITY INVOKER، فـ RLS هي اللي بتحكم (زي patch_033 بالظبط).
--   - chat_presence: SECURITY DEFINER لأن profiles.last_seen_at مش مقروء
--     للعميل بعد patch_045. نفس نص patch_045 بالحرف.
--   - cleanup_expired_statuses: نفس السلوك (بترجع عدد الصفوف الممسوحة،
--     وبتشتغل من pg_cron ومن التطبيق)، والزيادة الوحيدة إنها بتبعت
--     المسارات لـ media-cleanup. لو النداء فشل، حذف الصفوف بيكمّل زي
--     الأول (شبكة الأمان هي الـ sweep).
--
-- التحقق بعد التطبيق:
--   -- ١) الدالتين اتعملوا:
--   select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
--    where n.nspname='public' and proname in ('my_pinned_messages','chat_presence');
--   -- ٢) من حساب مسجل وعضو في محادثة:
--   select * from public.my_pinned_messages('<chat uuid>');   -- صفوف المثبت أو صفر
--   select * from public.chat_presence('<chat uuid>');        -- الأعضاء بس
--   -- ٣) من حساب مش عضو: الاتنين بيرجعوا صفر (مش خطأ).
--   -- ٤) التثبيت من التطبيق: رسالة تتثبت → تظهر في الشريط فوق الشات.
--   -- ٥) التنظيف: select public.cleanup_expired_statuses(); وبعدها
--   --    شوف logs دالة media-cleanup: لازم يظهر POST بحالة 200 وقت النداء.

begin;

-- ------------------------------------------------------------
-- ١) الرسايل المثبتة — القراءة في نداء واحد
-- ------------------------------------------------------------

create or replace function public.my_pinned_messages(p_chat uuid)
returns table (
  message_id  uuid,
  chat_id     uuid,
  sender_id   uuid,
  sender_name text,
  content     text,
  type        text,
  seq         bigint,
  created_at  timestamptz,
  pinned_at   timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select m.id,
         m.chat_id,
         m.sender_id,
         case when m.sender_id is null then 'حساب محذوف'
              else coalesce(p.display_name, p.username, '') end,
         m.content,
         m.type,
         m.seq,
         m.created_at,
         pm.pinned_at
    from public.pinned_messages pm
    join public.messages m on m.id = pm.message_id
    left join public.profiles p on p.id = m.sender_id
   where pm.chat_id = p_chat
     and public.is_chat_member(p_chat)
     and m.deleted_at is null
   order by pm.pinned_at desc
   limit 50;
$$;

revoke execute on function public.my_pinned_messages(uuid) from public, anon;
grant execute on function public.my_pinned_messages(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٢) حضور أعضاء المحادثة — دقة دقيقة + أونلاين
-- ------------------------------------------------------------

create or replace function public.chat_presence(p_chat uuid)
returns table (
  user_id          uuid,
  last_seen_bucket timestamptz,
  is_online        boolean
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select cm.user_id,
         date_trunc('minute', p.last_seen_at) as last_seen_bucket,
         coalesce(p.last_seen_at > now() - interval '2 minutes', false) as is_online
    from public.chat_members cm
    join public.profiles p on p.id = cm.user_id
   where cm.chat_id = p_chat
     and public.is_chat_member(p_chat)
   order by cm.user_id;
$$;

revoke execute on function public.chat_presence(uuid) from public, anon;
grant  execute on function public.chat_presence(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٣) تنظيف الحالات المنتهية — بيمسح من B2 كمان
-- ------------------------------------------------------------

create or replace function public.cleanup_expired_statuses()
returns integer
language plpgsql
security definer
set search_path = public, storage, pg_temp
as $$
declare
  v_deleted integer := 0;
  v_paths   text[] := '{}';
  v_chunk   text[];
  v_ids     uuid[] := '{}';
  r         record;
  i         integer;
begin
  -- العميل لازم يكون مسموح. النداء من pg_cron مالوش مستخدم، فبيمشي.
  if (select auth.uid()) is not null and not public.is_allowed((select auth.uid())) then
    raise exception 'invite_required';
  end if;

  select coalesce(array_agg(s.id), '{}'),
         coalesce(array_agg(s.media_path) filter (where s.media_path is not null), '{}')
    into v_ids, v_paths
    from public.statuses s
   where s.expires_at <= now();

  if array_length(v_ids, 1) is null then
    return 0;
  end if;

  if array_length(v_paths, 1) is not null then
    -- (أ) الميديا القديمة اللي لسه في باكت سوبابيز
    begin
      delete from storage.objects
       where bucket_id = 'chat-media' and name = any (v_paths);
    exception when others then null;
    end;

    -- (ب) الميديا على B2: نفس مسار private.post_media_delete اللي
    -- sweep_expired_media بيستخدمه، بس بالمسارات نفسها بدل ما نسيبها
    -- للـ sweep. بندفع ٥٠٠ مسار في النداء (سقف دالة media-cleanup).
    for i in 0 .. ((array_length(v_paths, 1) - 1) / 500) loop
      v_chunk := v_paths[(i * 500) + 1 : (i + 1) * 500];
      begin
        perform private.post_media_delete('chat-media', v_chunk);
      exception when others then
        -- التنظيف مش لازم يوقف حذف الصفوف؛ الـ sweep بيفضل شبكة أمان.
        null;
      end;
    end loop;
  end if;

  for r in select unnest(v_ids) as id loop
    delete from public.statuses where id = r.id;
    v_deleted := v_deleted + 1;
  end loop;

  return v_deleted;
end;
$$;

revoke execute on function public.cleanup_expired_statuses() from public, anon;
grant  execute on function public.cleanup_expired_statuses() to authenticated;

commit;

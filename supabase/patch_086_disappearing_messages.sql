-- patch_086_disappearing_messages.sql
-- الرسائل المختفية (٢٤ ساعة / ٧ أيام) — والإختفاء بيمسح الملف من التخزين فعلًا.
--
-- الفكرة:
--   ١) إعداد لكل محادثة: chats.disappearing_seconds = 0 / 86400 / 604800.
--   ٢) كل رسالة بتاخد expires_at وقت الإرسال من إعداد المحادثة ساعتها
--      (العدّاد يبدأ من لحظة الإرسال، مش من لحظة التفعيل).
--   ٣) RLS على messages بتخفي الصف المنتهي عن كل العملاء في نفس اللحظة،
--      فالرسالة "مختفية للكل" مش مخفية على جهاز واحد.
--   ٤) جوب كل دقيقة (private.purge_expired_messages) بيمسح الصفوف المنتهية
--      وبيحط مسار الميديا بتاعها في طابور (public.media_deletion_queue)،
--      وبعدين بينادي media-delete — نفس مسار الحذف اللي التطبيق بيستخدمه،
--      اللي بيمسح الأوبجكت من B2 وكل نسخه ويحرّر حجز المساحة.
--   ٥) الطابور بيتعاد إرساله كل دقيقة لحد ما media-delete يمسح الصف بعد نجاح
--      الحذف، فمفيش ملف بيتسيب ورا الصف (مفيش orphans).
--
-- كل ده إضافي: مفيش عمود بيتشال، مفيش سلوك قديم بيتغير، والرسائل القديمة
-- expires_at بتاعها null فمش هتتلمس. طالما مفيش محادثة مفعّلة، مفيش حذف.
--
-- الرجوع: patch_086_disappearing_messages_ROLLBACK.sql

begin;

-- ============================================================
-- ١) الإعداد على المحادثة
-- ============================================================

alter table public.chats
  add column if not exists disappearing_seconds integer not null default 0;

alter table public.chats drop constraint if exists chats_disappearing_valid;
alter table public.chats add constraint chats_disappearing_valid
  check (disappearing_seconds in (0, 86400, 604800));

comment on column public.chats.disappearing_seconds is
  'مدة اختفاء الرسائل في المحادثة: 0 = مقفول، 86400 = ٢٤ ساعة، 604800 = ٧ أيام';

-- ============================================================
-- ٢) وقت انتهاء الرسالة
-- ============================================================

alter table public.messages add column if not exists expires_at timestamptz;

comment on column public.messages.expires_at is
  'لحظة اختفاء الرسالة (created_at + إعداد المحادثة وقت الإرسال). null = مابتختفيش.';

-- فهرس جزئي: الجوب بيدوّر على المنتهي بس، والغالبية الكبرى null.
create index if not exists messages_expires_idx
  on public.messages (expires_at)
  where expires_at is not null;

-- التريجر بيشتغل قبل messages_set_seq (اللي بيزوّد seq ويحدّث المحادثة)،
-- فبيقرا الإعداد الحالي للمحادثة ويثبّته على الرسالة. أي تغيير في الإعداد
-- بعد كده بيسري على الرسائل الجديدة بس — ده سلوك واتساب وده المقصود:
-- مفيش رسالة قديمة بتتأثر بإعداد اتغيّر بعد ما اتبعتت.
create or replace function public.tg_message_expiry()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_seconds integer;
begin
  if new.expires_at is null then
    select nullif(c.disappearing_seconds, 0)
      into v_seconds
      from public.chats c
     where c.id = new.chat_id;

    if v_seconds is not null then
      new.expires_at := coalesce(new.created_at, now()) + make_interval(secs => v_seconds);
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists messages_set_expiry on public.messages;
create trigger messages_set_expiry
  before insert on public.messages
  for each row execute function public.tg_message_expiry();

revoke execute on function public.tg_message_expiry() from public, anon, authenticated;

-- ============================================================
-- ٣) RLS: الصف المنتهي مش موجود بالنسبة لأي عميل
-- ============================================================
-- نفس شرط العضوية القديم + شرط الوقت. الصف بيفضل في الجدول لحد ما الجوب
-- يمسحه (دقيقة كحد أقصى)، بس مفيش عميل بيقراه في أي لحظة بعد الانتهاء —
-- حتى لو كان offline وفتح التطبيق بعد ساعة.

drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (
    public.is_chat_member(chat_id)
    and (expires_at is null or expires_at > now())
  );

-- رسالة منتهية ما تتعدّلش (تعديل نص أو حذف ناعم) — مفيش عميل شايفها أصلًا.
drop policy if exists messages_update_own on public.messages;
create policy messages_update_own on public.messages
  for update to authenticated
  using (
    sender_id = (select auth.uid())
    and deleted_at is null
    and (expires_at is null or expires_at > now())
  )
  with check (sender_id = (select auth.uid()));

drop policy if exists messages_soft_delete_moderator on public.messages;
create policy messages_soft_delete_moderator on public.messages
  for update to authenticated
  using (
    public.chat_is_admin(chat_id)
    and deleted_at is null
    and (expires_at is null or expires_at > now())
  )
  with check (public.chat_is_admin(chat_id) and deleted_at is not null);

-- ============================================================
-- ٤) قائمة المحادثات: المعاينة ما تعرضش نص رسالة منتهية
-- ============================================================
-- نفس تعريف patch_062 بالحرف + disappearing_seconds، + حارس المعاينة:
-- لو آخر رسالة (seq = c.seq) منتهية، النص بيبان فاضي من غير انتظار الجوب.

create or replace view public.chat_list with (security_invoker = true) as
select c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
       case
         when c.seq <= coalesce(m.cleared_seq, 0::bigint) then ''::text
         when exists (
           select 1 from public.messages lm
            where lm.chat_id = c.id
              and lm.seq = c.seq
              and lm.expires_at is not null
              and lm.expires_at <= now()
         ) then ''::text
         else c.last_message_text
       end as last_message_text,
       c.last_message_at, c.last_sender_id, m.role as my_role,
       (select coalesce(json_agg(json_build_object(
         'user_id', cm.user_id,
         'role', cm.role,
         'username', p.username,
         'display_name', p.display_name,
         'avatar_url', p.avatar_url,
         'last_read_seq', case when c.type = 'direct'::text then cm.last_read_seq else null::bigint end
       )), '[]'::json)
        from public.chat_members cm
        left join public.profiles p on p.id = cm.user_id
        where cm.chat_id = c.id) as members,
       m.last_read_seq as my_last_read_seq,
       greatest(c.seq - coalesce(m.last_read_seq, 0::bigint), 0::bigint) as unread_count,
       (select min(cm2.last_read_seq)
          from public.chat_members cm2
         where cm2.chat_id = c.id and cm2.user_id <> (select auth.uid())) as group_min_read_seq,
       c.disappearing_seconds
  from public.chats c
  join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid());

revoke all on public.chat_list from anon;
grant select on public.chat_list to authenticated;

-- ============================================================
-- ٤-ب) حارس نوع 'system': نفس الحارس القديم، بس بيسمح لمسار السيرفر
-- ============================================================
-- العميل ما يقدرش يبعت نوع 'system' (انتحال إشعارات النظام) — الشرط لسه
-- قايم زي ما هو. اللي اتغيّر إن دالة set_chat_disappearing (SECURITY
-- DEFINER) بتعلّم المعاملة بمفتاح محلي قبل الإدراج. المفتاح ده مش
-- باراميتر ومفيش أي طريق للعميل يضبطه: set_config بـis_local = true
-- بيتصفّر مع نهاية المعاملة، ومفيش دالة عمومية بتقبله من العميل.
create or replace function public.tg_guard_message_insert()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reply_chat uuid;
begin
  if new.type = 'system'
     and coalesce(current_setting('app.system_message', true), '') <> 'on' then
    raise exception 'system messages are server-only';
  end if;

  if new.reply_to is not null then
    select chat_id into v_reply_chat
      from public.messages
     where id = new.reply_to;

    if v_reply_chat is null then
      raise exception 'reply target not found';
    end if;
    if v_reply_chat <> new.chat_id then
      raise exception 'reply target is in another chat';
    end if;
  end if;

  return new;
end;
$$;

revoke execute on function public.tg_guard_message_insert() from public, anon, authenticated;

-- ============================================================
-- ٥) تغيير الإعداد من التطبيق
-- ============================================================

create or replace function public.set_chat_disappearing(p_chat uuid, p_seconds integer)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_seconds integer := coalesce(p_seconds, 0);
  v_type    text;
  v_text    text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;
  if v_seconds not in (0, 86400, 604800) then
    raise exception 'مدة غير معروفة';
  end if;

  select type into v_type from public.chats where id = p_chat;
  if v_type is null then raise exception 'chat not found'; end if;

  -- الفردية: أي طرف بيفعّلها (زي واتساب). الجروب: المالك/الأدمن بس.
  if v_type = 'group' then
    if not public.chat_is_admin(p_chat) then
      raise exception 'الأدمن أو المالك بس يغيّر الإعداد ده';
    end if;
  else
    if not public.chat_can_write(p_chat) then
      raise exception 'مش مسموح';
    end if;
  end if;

  update public.chats
     set disappearing_seconds = v_seconds
   where id = p_chat;

  v_text := case v_seconds
    when 86400 then 'تم تشغيل الرسائل المختفية. الرسائل الجديدة هتختفي بعد ٢٤ ساعة من إرسالها.'
    when 604800 then 'تم تشغيل الرسائل المختفية. الرسائل الجديدة هتختفي بعد ٧ أيام من إرسالها.'
    else 'تم إيقاف الرسائل المختفية. الرسائل الجديدة مش هتختفي.'
  end;

  -- إشعار داخل المحادثة: الرسالة النظامية بتظهر للكل، وبتاخد expires_at
  -- زي أي رسالة تانية (لو الإعداد اتفعّل) لأن التريجر بيحسبها وقت الإدراج.
  --
  -- الحارس بيرفض 'system' من أي عميل. إحنا هنا جوه SECURITY DEFINER،
  -- فبنعلّم المعاملة بمفتاح محلي قبل الإدراج ونشيله بعده. العميل ما يقدرش
  -- يضبط المفتاح ده: مفيش باراميتر ليه ولا دالة عمومية بتقبله.
  perform set_config('app.system_message', 'on', true);
  insert into public.messages (chat_id, sender_id, content, type)
  values (p_chat, v_me, v_text, 'system');
  perform set_config('app.system_message', 'off', true);

  perform realtime.send(
    jsonb_build_object(
      'event', 'disappearing_changed',
      'chat_id', p_chat,
      'seconds', v_seconds,
      'by', v_me
    ),
    'disappearing_changed',
    'chat:' || p_chat::text,
    true
  );

  return v_seconds;
end;
$$;

revoke execute on function public.set_chat_disappearing(uuid, integer) from public, anon;
grant  execute on function public.set_chat_disappearing(uuid, integer) to authenticated;

-- ============================================================
-- ٦) طابور حذف الميديا
-- ============================================================
-- الصف بيفضل موجود لحد ما media-delete يأكد إن الأوبجكت اتشال من B2 (أو
-- كان مش موجود أصلًا). لو النداء فشل أو الشبكة وقعت، الصف بيفضل والجوب
-- بيعيد المحاولة. يعني مفيش ملف بيتسيب ورا الرسالة المحذوفة.

create table if not exists public.media_deletion_queue (
  path            text primary key,
  chat_id         uuid,
  reason          text not null default 'disappearing',
  attempts        integer not null default 0,
  last_attempt_at timestamptz,
  created_at      timestamptz not null default now()
);

create index if not exists media_deletion_queue_pending_idx
  on public.media_deletion_queue (created_at)
  where attempts < 8;

alter table public.media_deletion_queue enable row level security;
revoke all on public.media_deletion_queue from public, anon, authenticated;
grant select, insert, update, delete on public.media_deletion_queue to service_role;

-- ============================================================
-- ٧) إرسال الطابور لـ media-delete
-- ============================================================
-- نفس شكل private.sweep_b2_versions (patch_085): العنوان والسر من
-- private.push_config، فمفيش سر جديد بيتكتب في الداتابيز.

create or replace function private.dispatch_media_deletions(p_limit integer default 200)
returns bigint
language plpgsql
security definer
set search_path = 'private', 'public', 'pg_temp'
as $$
declare
  cfg     private.push_config;
  v_url   text;
  v_paths text[];
  v_req   bigint;
begin
  select * into cfg from private.push_config where id;
  if cfg.url is null or cfg.url = '' or position('PUT_PROJECT_REF' in cfg.url) > 0
     or cfg.secret is null or char_length(cfg.secret) < 24 then
    return null;
  end if;
  v_url := replace(cfg.url, '/functions/v1/push', '/functions/v1/media-delete');
  if v_url = cfg.url then
    return null;
  end if;

  with pending as (
    select q.path
      from public.media_deletion_queue q
     where q.attempts < 8
       and (q.last_attempt_at is null or q.last_attempt_at < now() - interval '1 minute')
     order by q.created_at
     limit greatest(coalesce(p_limit, 200), 1)
     for update skip locked
  ), marked as (
    update public.media_deletion_queue q
       set attempts = q.attempts + 1,
           last_attempt_at = now()
      from pending
     where q.path = pending.path
    returning q.path
  )
  select array_agg(path) into v_paths from marked;

  if v_paths is null or array_length(v_paths, 1) is null then
    return null;
  end if;

  select net.http_post(
    url := v_url,
    headers := jsonb_strip_nulls(jsonb_build_object(
      'Content-Type', 'application/json',
      'x-webhook-secret', cfg.secret,
      'apikey', cfg.apikey,
      'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end
    )),
    body := jsonb_build_object('paths', to_jsonb(v_paths)),
    timeout_milliseconds := 60000
  ) into v_req;

  return v_req;
end;
$$;

revoke all on function private.dispatch_media_deletions(integer) from public, anon, authenticated;
grant execute on function private.dispatch_media_deletions(integer) to service_role;

-- ============================================================
-- ٨) الجوب: مسح الرسائل المنتهية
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

-- ============================================================
-- ٩) الجدولة
-- ============================================================

do $$
begin
  perform cron.unschedule('messages-expiry-purge');
exception when others then
  null;
end
$$;

select cron.schedule('messages-expiry-purge', '* * * * *', $$select private.purge_expired_messages(500)$$);

do $$
begin
  perform cron.unschedule('media-deletion-retry');
exception when others then
  null;
end
$$;

-- إعادة إرسال أي حذف لسه مااتأكدش. كل دقيقة، والشرط جوه الدالة بيمنع
-- إغراق نفس المسار (دقيقة بين المحاولات، ٨ محاولات كحد أقصى).
select cron.schedule('media-deletion-retry', '* * * * *', $$select private.dispatch_media_deletions(200)$$);

commit;

-- ============================================================
--  patch_152 — نوع آخر رسالة في قايمة المحادثات
-- ============================================================
-- ليه: الكلاينت بيقرا `last_message_type` من `chat_list`
-- (chat_summary.dart:324 → chat_list_preview.dart:81 → mediaPreviewLabel)
-- عشان يعرض «صورة» / «رسالة صوتية» / «ملصق» / «ملف» مكان النص الفاضي.
-- العمود مش موجود في القاعدة، فالقيمة دايمًا null، والمعاينة بتطلع فاضية
-- لأي محادثة آخر رسالة فيها ميديا → «ابدأ الكلام» للفردية وعدد الأعضاء
-- للمجموعة، يعني محادثة شغالة بتبان جديدة.
--
-- القيم هي نفس قيم `messages.type` حرفيًا — دي اللي الكلاينت بيفرّق بيها
-- (mediaPreviewLabel): 'image', 'voice', 'sticker', 'file'/'video'.
-- و'text' و'system' بيسيبوا المعاينة ترجع للنص نفسه.
--
-- التحديث في نفس مسارات `last_message_text` بالظبط — مفيش تريجر جديد:
--   ١) public.tg_message_seq()              — رسالة جديدة
--   ٢) public.tg_guard_message_update()     — تعديل/حذف ناعم
--   ٣) private.purge_expired_messages()     — بعد مسح رسايل منتهية
--   ٤) + تعبئة الصفوف الموجودة مرة واحدة
--
-- الـview: العمود بيتضاف في الآخر، وبنفس قواعد إخفاء المعاينة (محادثة
-- ممسوحة أو آخر رسالة منتهية) — النوع بيبقى null في الحالتين دول، عشان
-- الكلاينت ما يعرضش «صورة» على محادثة المفروض تبان فاضية.
--
-- التراجع: patch_152_last_message_type_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) العمود
-- ------------------------------------------------------------
alter table public.chats
  add column if not exists last_message_type text;

comment on column public.chats.last_message_type is
  'نوع آخر رسالة، نفس قيم messages.type. بيتحدّث مع last_message_text في '
  'نفس المسارات: tg_message_seq، tg_guard_message_update، '
  'purge_expired_messages. null = مش معروف (صفوف قديمة قبل patch_152).';

-- ------------------------------------------------------------
-- ٢) رسالة جديدة — نفس دالة patch_000a + سطر النوع
-- ------------------------------------------------------------
create or replace function public.tg_message_seq()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.chats
     set seq               = chats.seq + 1,
         last_message_text = left(new.content, 140),
         last_message_at   = new.created_at,
         last_sender_id    = new.sender_id,
         last_message_type = new.type
   where id = new.chat_id
  returning seq into new.seq;

  if new.seq is null then
    raise exception 'chat % not found', new.chat_id;
  end if;
  return new;
end;
$$;

-- ------------------------------------------------------------
-- ٣) تعديل / حذف ناعم — نفس دالة patch_031b + النوع
-- ------------------------------------------------------------
create or replace function public.tg_guard_message_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
 v_me uuid := (select auth.uid());
begin
 if pg_trigger_depth() > 1 and new.sender_id is null and old.sender_id is not null then
   return new;
 end if;

 if new.id <> old.id
 or new.chat_id <> old.chat_id
 or new.sender_id <> old.sender_id
 or new.seq <> old.seq
 or new.created_at <> old.created_at
 or new.type <> old.type then
 raise exception 'immutable column';
 end if;

 if old.deleted_at is not null then
 raise exception 'message already deleted';
 end if;

 if new.content is distinct from old.content then
 if v_me is not null and old.sender_id <> v_me then
 raise exception 'only the author can edit';
 end if;
 new.edited_at := now();
 else
 new.edited_at := old.edited_at;
 end if;

 if new.deleted_at is not null then
 new.deleted_at := now();
 new.content := '—';
 new.metadata := '{}'::jsonb;
 new.edited_at := old.edited_at;
 end if;

 if new.content is distinct from old.content or new.deleted_at is not null then
 update public.chats
 set last_message_text = case
 when new.deleted_at is not null then 'رسالة محذوفة'
 else left(new.content, 140)
 end,
 last_message_type = new.type
 where id = new.chat_id and seq = new.seq;
 end if;

 return new;
end;
$$;

-- ------------------------------------------------------------
-- ٤) مسح الرسايل المنتهية — نفس دالة patch_134 + النوع
-- ------------------------------------------------------------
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
    --    النوع بيتحسب من نفس الرسالة اللي النص اتاخد منها، وبيرجع null لو
    --    مفيش رسالة باقية — عشان مايفضلش نوع قديم على محادثة فاضية.
    update public.chats c
       set last_message_text = coalesce((
             select left(m.content, 140)
               from public.messages m
              where m.chat_id = c.id
                and m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
              order by m.seq desc
              limit 1), ''),
           last_message_type = (
             select m.type
               from public.messages m
              where m.chat_id = c.id
                and m.deleted_at is null
                and (m.expires_at is null or m.expires_at > now())
              order by m.seq desc
              limit 1),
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

-- ------------------------------------------------------------
-- ٥) تعبئة الصفوف الموجودة (مرة واحدة، idempotent)
-- ------------------------------------------------------------
-- النوع من الرسالة اللي رقمها = رقم آخر رسالة في المحادثة، نفس الصف اللي
-- last_message_text اتاخد منه. المحادثات اللي آخر رسالة فيها اتمسحت خلاص
-- (مسح منتهية) بتفضل null، والـview بيعرضها فاضية زي ما هي.
update public.chats c
   set last_message_type = m.type
  from public.messages m
 where m.chat_id = c.id
   and m.seq = c.seq
   and c.last_message_type is null;

-- ------------------------------------------------------------
-- ٦) العمود في chat_list (آخر الأعمدة) — نفس تعريف patch_143 + عمود واحد
-- ------------------------------------------------------------
create or replace view public.chat_list
with (security_invoker = true) as
select
  c.id,
  c.type,
  c.title,
  c.photo_url,
  c.direct_key,
  c.seq,
  case
    when c.seq <= coalesce(m.cleared_seq, 0) then ''::text
    when exists (
      select 1 from public.messages lm
       where lm.chat_id = c.id and lm.seq = c.seq
         and lm.expires_at is not null and lm.expires_at <= now()
    ) then ''::text
    else c.last_message_text
  end as last_message_text,
  c.last_message_at,
  c.last_sender_id,
  m.role as my_role,
  (
    select coalesce(json_agg(json_build_object(
      'user_id', cm.user_id,
      'role', cm.role,
      'username', p.username,
      'display_name', p.display_name,
      'avatar_url', p.avatar_url,
      'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end
    )), '[]'::json)
      from public.chat_members cm
      left join public.profiles p on p.id = cm.user_id
     where cm.chat_id = c.id
  ) as members,
  m.last_read_seq as my_last_read_seq,
  greatest(c.seq - coalesce(m.last_read_seq, 0), 0) as unread_count,
  (
    select min(cm2.last_read_seq)
      from public.chat_members cm2
     where cm2.chat_id = c.id
       and cm2.user_id <> (select auth.uid())
  ) as group_min_read_seq,
  c.disappearing_seconds,

  -- ------- جديد في patch_109 (آخر الأعمدة) -------
  m.pinned_at,
  m.muted_until,
  m.archived_at,
  greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) as my_read_anchor_seq,
  case
    when greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) < c.seq
      then greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)) + 1
    else 0
  end as first_unread_seq,
  greatest(
    c.seq - greatest(coalesce(m.last_read_seq, 0), coalesce(m.cleared_seq, 0)),
    0
  ) as unread_after_clear,

  -- ------- جديد في patch_137 (آخر عمود) -------
  -- مين يقدر يبعت في المجموعة. للفردية القيمة مش مستخدمة (الفردية
  -- مالهاش إعداد زي ده)، والكلاينت بيعرض الصف للمجموعات بس.
  c.send_permission,

  -- ------- جديد في patch_143 (آخر عمود) -------
  -- مين يقدر يضيف أعضاء للمجموعة. للفردية مش مستخدم.
  c.add_permission,

  -- ------- جديد في patch_152 (آخر عمود) -------
  -- نوع آخر رسالة، بنفس قواعد إخفاء last_message_text فوق: محادثة ممسوحة
  -- أو آخر رسالة منتهية → null، عشان الكلاينت ما يكتبش «صورة» مكان
  -- «ابدأ الكلام».
  case
    when c.seq <= coalesce(m.cleared_seq, 0) then null::text
    when exists (
      select 1 from public.messages lm
       where lm.chat_id = c.id and lm.seq = c.seq
         and lm.expires_at is not null and lm.expires_at <= now()
    ) then null::text
    else c.last_message_type
  end as last_message_type
from public.chats c
join public.chat_members m
  on m.chat_id = c.id and m.user_id = (select auth.uid());

commit;

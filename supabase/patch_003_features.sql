-- ============================================================
--  patch_003_features.sql
--  شغّله بعد patch_002. آمن يتشغّل أكتر من مرة.
--
--  بيعمل:
--   1) عدّاد غير المقروء جوه chat_list (من غير صف لكل رسالة)
--   2) دالة mark_read آمنة (الرقم ما يرجعش لورا أبداً)
--   3) جدول app_config عشان نجبر التطبيق القديم يتحدّث
--   4) باكت التخزين chat-media + صلاحياته
--   5) فهرس بيسرّع عدّاد غير المقروء
-- ============================================================

-- ------------------------------------------------------------
-- 1) فهرس للعدّاد
-- ------------------------------------------------------------
create index if not exists messages_chat_seq_live_idx
  on public.messages (chat_id, seq)
  where deleted_at is null;

-- ------------------------------------------------------------
-- 2) chat_list: آخر قراءة + عدد غير المقروء
--
-- الرقم = seq المحادثة ناقص آخر قراءة. مفيش COUNT على جدول الرسايل
-- أصلاً، فالكلام ده ثابت السرعة مهما كبر الجدول.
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
  c.last_message_text,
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
      -- في الفردية بس: علامة "تمت القراءة" محتاجة رقم الطرف التاني.
      -- في الجروب بنعرض الأقل بين الأعضاء بدل ما نكشف قراءة كل واحد.
      'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end
    )), '[]'::json)
    from public.chat_members cm
    left join public.profiles p on p.id = cm.user_id
    where cm.chat_id = c.id
  ) as members,
  -- الأعمدة الجديدة لازم تكون في الآخر: create or replace view
  -- مش بيسمح بتغيير ترتيب الأعمدة القديمة.
  m.last_read_seq as my_last_read_seq,
  greatest(c.seq - coalesce(m.last_read_seq, 0), 0) as unread_count,
  -- أقل رقم قراءة بين باقي الأعضاء: منها بنعرف إن الجروب كله قرأ الرسالة.
  (
    select min(cm2.last_read_seq)
      from public.chat_members cm2
     where cm2.chat_id = c.id
       and cm2.user_id <> (select auth.uid())
  ) as group_min_read_seq
from public.chats c
join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid());

revoke all on public.chat_list from anon;
grant select on public.chat_list to authenticated;

-- ------------------------------------------------------------
-- 3) mark_read: تحديث واحد لكل فتح، والرقم ما يرجعش لورا
-- ------------------------------------------------------------
create or replace function public.mark_read(p_chat uuid, p_seq bigint)
returns bigint
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
  v_chat_seq bigint;
  v_new bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;

  -- بنحدّ الرقم بسقف المحادثة نفسها. من غير الحد ده، أي عميل يقدر يبعت
  -- رقم ضخم ويخلي حالته "مقروء" للأبد وعلامات القراءة بتاعت الطرف التاني تكذب.
  select seq into v_chat_seq from public.chats where id = p_chat;
  if v_chat_seq is null then raise exception 'chat not found'; end if;

  update public.chat_members
     set last_read_seq = greatest(
           coalesce(last_read_seq, 0),
           least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
         )
   where chat_id = p_chat
     and user_id = v_me
  returning last_read_seq into v_new;

  return coalesce(v_new, 0);
end;
$$;

revoke execute on function public.mark_read(uuid, bigint) from public, anon;
grant  execute on function public.mark_read(uuid, bigint) to authenticated;

-- ------------------------------------------------------------
-- 4) app_config: إجبار التحديث
-- ------------------------------------------------------------
create table if not exists public.app_config (
  id                int primary key default 1 check (id = 1),
  min_supported_build int not null default 1,
  latest_build      int not null default 1,
  download_url      text not null default '',
  release_notes     text,
  updated_at        timestamptz not null default now()
);

alter table public.app_config enable row level security;
revoke all on public.app_config from anon;
revoke insert, update, delete, truncate on public.app_config from public, anon, authenticated;
grant select on public.app_config to authenticated;

drop policy if exists app_config_read on public.app_config;
create policy app_config_read on public.app_config
  for select to authenticated using (true);

insert into public.app_config (id, min_supported_build, latest_build, download_url, release_notes)
values (1, 1, 1, '', 'النسخة الأولى')
on conflict (id) do update
  set min_supported_build = excluded.min_supported_build,
      latest_build        = excluded.latest_build,
      download_url        = excluded.download_url,
      release_notes       = excluded.release_notes,
      updated_at          = now();

-- ------------------------------------------------------------
-- 6) العضو الجديد ما يشوفش تاريخ المحادثة كله "غير مقروء"
--
-- من غير السطر ده، أي حد بيتضاف لمحادثة قديمة بيلاقي عندّه مئات
-- رسايل غير مقروءة من يوم ما اتولدت المحادثة.
-- ------------------------------------------------------------
create or replace function public.tg_member_join_read()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if coalesce(new.last_read_seq, 0) = 0 then
    update public.chat_members
       set last_read_seq = coalesce((select seq from public.chats where id = new.chat_id), 0)
     where chat_id = new.chat_id
       and user_id = new.user_id;
  end if;
  return null;
end;
$$;

revoke execute on function public.tg_member_join_read() from public, anon, authenticated;

drop trigger if exists chat_members_join_read on public.chat_members;
create trigger chat_members_join_read
  after insert on public.chat_members
  for each row execute function public.tg_member_join_read();

-- ------------------------------------------------------------
-- 5) باكت التخزين للصور والفويس
--
-- خاص (public = false). المسار: <chat_id>/<user_id>/<client_msg_id>.<ext>
-- والصلاحية بتتحقق من العضوية من أول مجلد في المسار.
-- ------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'chat-media', 'chat-media', false, 1048576,
  array['image/jpeg','image/png','image/webp','audio/mp4','audio/aac','audio/ogg']
)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists chat_media_select on storage.objects;
create policy chat_media_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-media'
    and exists (
      select 1 from public.chat_members cm
       where cm.chat_id::text = (storage.foldername(name))[1]
         and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists chat_media_insert on storage.objects;
create policy chat_media_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'chat-media'
    and array_length(storage.foldername(name), 1) = 2
    and (storage.foldername(name))[2] = (select auth.uid())::text
    and exists (
      select 1 from public.chat_members cm
       where cm.chat_id::text = (storage.foldername(name))[1]
         and cm.user_id = (select auth.uid())
         and public.chat_can_write(cm.chat_id)
    )
  );

-- مفيش update ولا delete من التطبيق: الصور مش بتتعدّل بعد الرفع.

-- ============================================================
--  patch_161 — نافذة «حذف للجميع» على السيرفر + تنضيف الميديا + لمحة الرد
-- ============================================================
-- ليه:
--  ١) النافذة كانت بتتحسب في الكلاينت بساعة **الجهاز**، والبند يظهر/يختفي
--     على أساسها. ساعة جهاز غلط (أو متأخرة ساعات) كانت تخفي البند أو
--     تظهره وهو هيفشل. الحل: العمود `delete_everyone_until` بيتحسب وقت
--     الإرسال من ساعة السيرفر، والكلاينت بيقارن بساعة السيرفر كمان.
--  ٢) المدة بقت ٤٨ ساعة (١٧٢٨٠٠ ثانية) بدل ساعة.
--  ٣) الرسالة المحذوفة للجميع: أي رد كان بيقتبسها لازم يبقى «رسالة محذوفة»
--     على السيرفر (مش في الكلاينت)، عشان توصل للطرف التاني أوفلاين كمان.
--  ٤) ميديا الرسالة المحذوفة: السيرفر بيقول للكلاينت المسار **بس لو**
--     مفيش رسالة تانية غير محذوفة بتشاور على نفس الملف.
--
-- التراجع: patch_161_delete_window_media_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) العمود + القيمة الافتراضية الجديدة
-- ------------------------------------------------------------
alter table public.messages
  add column if not exists delete_everyone_until timestamptz;

comment on column public.messages.delete_everyone_until is
  'آخر لحظة يقدر فيها المرسل يحذف الرسالة للجميع. بتتحسب وقت الإرسال من ساعة السيرفر.';

update public.app_remote_config
   set payload = jsonb_set(
         payload,
         '{limits,delete_everyone_seconds}',
         '172800'::jsonb,
         true
       )
 where config_key = 'global';

-- الرسايل القديمة: نفس القاعدة، النافذة من وقت الإنشاء.
update public.messages
   set delete_everyone_until = created_at + interval '172800 seconds'
 where delete_everyone_until is null;

-- ------------------------------------------------------------
-- ٢) التريجر: بيحط النافذة على كل رسالة جديدة (ساعة السيرفر)
-- ------------------------------------------------------------
create or replace function public.tg_message_seq()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_window integer;
begin
  select coalesce((payload #>> '{limits,delete_everyone_seconds}')::int, 172800)
    into v_window
    from public.app_remote_config
   where config_key = 'global';
  v_window := coalesce(v_window, 172800);

  update public.chats
     set seq               = chats.seq + 1,
         last_message_text = left(new.content, 140),
         last_message_at   = new.created_at,
         last_sender_id    = new.sender_id
   where id = new.chat_id
  returning seq into new.seq;

  if new.seq is null then
    raise exception 'chat % not found', new.chat_id;
  end if;

  new.delete_everyone_until :=
      coalesce(new.created_at, now()) + make_interval(secs => v_window);

  return new;
end;
$$;

-- ------------------------------------------------------------
-- ٣) «حذف للجميع»: نافذة من العمود + تحديث لمحات الردود
-- ------------------------------------------------------------
create or replace function public.delete_message_for_everyone(p_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me       uuid := (select auth.uid());
  v_msg      public.messages%rowtype;
  v_window   integer;
  v_is_admin boolean;
  v_is_group boolean;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required' using errcode = '28000';
  end if;
  if p_id is null then
    return false;
  end if;
  if not private.bump_rate('deleveryone:' || v_me::text, 30, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  select * into v_msg from public.messages where id = p_id;
  if not found then
    return false;
  end if;
  if v_msg.deleted_at is not null then
    return false;
  end if;

  select (c.type = 'group') into v_is_group
    from public.chats c where c.id = v_msg.chat_id;
  v_is_admin := coalesce(v_is_group, false) and public.chat_is_admin(v_msg.chat_id);

  if v_msg.sender_id <> v_me and not v_is_admin then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  -- النافذة على رسالتك إنت بس، وبتتقرا من الصف نفسه (ساعة السيرفر).
  if v_msg.sender_id = v_me then
    if v_msg.delete_everyone_until is null then
      select coalesce((payload #>> '{limits,delete_everyone_seconds}')::int, 172800)
        into v_window
        from public.app_remote_config
       where config_key = 'global';
      v_window := coalesce(v_window, 172800);
    end if;

    if now() >= coalesce(
         v_msg.delete_everyone_until,
         v_msg.created_at + make_interval(secs => v_window)
       ) then
      raise exception 'delete window closed' using errcode = '22023';
    end if;
  end if;

  update public.messages
     set deleted_at = now()
   where id = p_id;

  -- أي رد كان بيقتبس الرسالة دي: اللمحة المحفوظة بتتحول لـ«رسالة محذوفة»،
  -- فالطرف التاني أوفلاين لما يرجع بياخدها كده مع التحديث.
  update public.messages
     set metadata = jsonb_set(metadata, '{reply_snapshot,preview}', '"رسالة محذوفة"'::jsonb, true)
   where metadata -> 'reply_snapshot' ->> 'id' = p_id::text
     and id <> p_id;

  return true;
end;
$$;

revoke all on function public.delete_message_for_everyone(uuid) from public, anon;
grant execute on function public.delete_message_for_everyone(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) مسار ميديا الرسالة المحذوفة — لو مفيش مرجع تاني
-- ------------------------------------------------------------
-- بيرجّع المسار لو: الرسالة محذوفة، واللي بيسأل عضو في المحادثة، ومفيش أي
-- رسالة تانية **غير محذوفة** بتشاور على نفس الملف. غير كده null.
create or replace function public.message_media_path(p_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me    uuid := (select auth.uid());
  v_path  text;
  v_chat  uuid;
  v_others integer;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select m.metadata ->> 'path', m.chat_id
    into v_path, v_chat
    from public.messages m
   where m.id = p_id
     and m.deleted_at is not null;

  if v_path is null or v_chat is null then
    return null;
  end if;

  if not exists (
    select 1 from public.chat_members cm
     where cm.chat_id = v_chat and cm.user_id = v_me
  ) then
    raise exception 'not a member' using errcode = '42501';
  end if;

  select count(*) into v_others
    from public.messages m2
   where m2.deleted_at is null
     and m2.id <> p_id
     and m2.metadata ->> 'path' = v_path;

  if v_others > 0 then
    return null;
  end if;

  return v_path;
end;
$$;

revoke all on function public.message_media_path(uuid) from public, anon;
grant execute on function public.message_media_path(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٥) ساعة السيرفر للكلاينت
-- ------------------------------------------------------------
create or replace function public.server_now()
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$ select now(); $$;

revoke all on function public.server_now() from public, anon;
grant execute on function public.server_now() to authenticated;

commit;

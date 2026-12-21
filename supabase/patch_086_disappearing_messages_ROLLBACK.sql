-- patch_086_disappearing_messages_ROLLBACK.sql
-- رجوع patch_086 بالكامل: الإعداد، والعمود، والتريجر، والسياسات، والجوبات.
--
-- تحذير: بيشيل الأعمدة نفسها، فإعدادات المحادثات وقيم expires_at بتضيع.
-- الميديا اللي اتحذفت فعلًا مش بترجع (الحذف من B2 نهائي).

begin;

-- ١) الجدولة
do $$
begin
  perform cron.unschedule('messages-expiry-purge');
exception when others then
  null;
end
$$;

do $$
begin
  perform cron.unschedule('media-deletion-retry');
exception when others then
  null;
end
$$;

-- ٢) الدوال
drop function if exists private.purge_expired_messages(integer);
drop function if exists private.dispatch_media_deletions(integer);
drop function if exists public.set_chat_disappearing(uuid, integer);

drop trigger if exists messages_set_expiry on public.messages;
drop function if exists public.tg_message_expiry();

-- ٣) السياسات زي ما كانت قبل الباتش
drop policy if exists messages_select_member on public.messages;
create policy messages_select_member on public.messages
  for select to authenticated
  using (public.is_chat_member(chat_id));

drop policy if exists messages_update_own on public.messages;
create policy messages_update_own on public.messages
  for update to authenticated
  using (sender_id = (select auth.uid()) and deleted_at is null)
  with check (sender_id = (select auth.uid()));

drop policy if exists messages_soft_delete_moderator on public.messages;
create policy messages_soft_delete_moderator on public.messages
  for update to authenticated
  using (public.chat_is_admin(chat_id) and deleted_at is null)
  with check (public.chat_is_admin(chat_id) and deleted_at is not null);

-- ٤) قائمة المحادثات زي patch_062 (من غير disappearing_seconds)
create or replace view public.chat_list with (security_invoker = true) as
select c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
       case when c.seq <= coalesce(m.cleared_seq,0) then ''::text else c.last_message_text end as last_message_text,
       c.last_message_at, c.last_sender_id, m.role as my_role,
       (select coalesce(json_agg(json_build_object(
         'user_id', cm.user_id, 'role', cm.role, 'username', p.username,
         'display_name', p.display_name, 'avatar_url', p.avatar_url,
         'last_read_seq', case when c.type = 'direct' then public.settings_visible_receipt(c.id,cm.user_id) end
       )), '[]'::json)
        from public.chat_members cm left join public.profiles_public p on p.id = cm.user_id
        where cm.chat_id = c.id) as members,
       progress.seq as my_last_read_seq,
       greatest(c.seq - coalesce(progress.seq,0),0) as unread_count,
       (select min(coalesce(public.settings_visible_receipt(c.id,cm2.user_id),0))
          from public.chat_members cm2 where cm2.chat_id = c.id and cm2.user_id <> (select auth.uid())) as group_min_read_seq
  from public.chats c join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid())
 cross join lateral (select public.settings_own_read_progress(c.id) as seq) progress;

revoke all on public.chat_list from anon;
grant select on public.chat_list to authenticated;

-- ٤-ب) رجّع حارس 'system' لنسخته الأصلية (patch_004)
create or replace function public.tg_guard_message_insert()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_reply_chat uuid;
begin
  if new.type = 'system' then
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

-- ٥) الطابور والأعمدة
drop table if exists public.media_deletion_queue;

drop index if exists public.messages_expires_idx;
alter table public.messages drop column if exists expires_at;

alter table public.chats drop constraint if exists chats_disappearing_valid;
alter table public.chats drop column if exists disappearing_seconds;

commit;

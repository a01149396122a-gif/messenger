-- patch_106_unread_and_description.sql
-- «تحديد كغير مقروء» + «وصف المجموعة». NOT APPLIED — للمراجعة والتطبيق.
--
-- ١. mark_unread: الشارة بترجع من غير ما توصل رسالة جديدة. الطريقة:
--    آخر رقم قراءة بيتنزّل لرقم قبل آخر رسالة في المحادثة (unread = 1).
--    الدالة بتقرا آخر seq من messages وبتحدّث صف العضوية بتاعي أنا بس.
--    مفيش تغيير في الشكل: نفس عمود last_read_seq اللي mark_read بتكتب فيه.
--
-- ٢. وصف المجموعة: عمود على chats + دالة بتسمح للأدمن/المالك بس.
--    القراءة من الجدول مباشرة (RLS العضوية زي الاسم)، والكتابة من الدالة.

begin;

-- ---------- ١) تحديد كغير مقروء ----------
create or replace function public.mark_unread(p_chat uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_last  integer;
  v_out   integer;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  select coalesce(max(m.seq), 0) into v_last
    from public.messages m
   where m.chat_id = p_chat;

  -- محادثة من غير رسايل مالهاش معنى «غير مقروء».
  if v_last <= 0 then
    return 0;
  end if;

  update public.chat_members
     set last_read_seq = least(coalesce(last_read_seq, 0), v_last - 1)
   where chat_id = p_chat and user_id = v_me
  returning last_read_seq into v_out;

  return coalesce(v_out, 0);
end;
$$;

revoke execute on function public.mark_unread(uuid) from public, anon;
grant  execute on function public.mark_unread(uuid) to authenticated;

-- ---------- ٢) وصف المجموعة ----------
alter table public.chats
  add column if not exists description text;

alter table public.chats
  drop constraint if exists chats_description_len;
alter table public.chats
  add constraint chats_description_len
  check (description is null or char_length(description) <= 512);

create or replace function public.set_chat_description(p_chat uuid, p_description text)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_role text;
  v_out  text;
begin
  if v_me is null then raise exception 'not signed in'; end if;

  select cm.role::text into v_role
    from public.chat_members cm
   where cm.chat_id = p_chat and cm.user_id = v_me;

  if v_role is null then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;
  if v_role not in ('owner', 'admin') then
    raise exception 'admins only';
  end if;

  update public.chats
     set description = nullif(btrim(coalesce(p_description, '')), '')
   where id = p_chat and type = 'group'
  returning description into v_out;

  if not found then
    raise exception 'groups only';
  end if;

  return v_out;
end;
$$;

revoke execute on function public.set_chat_description(uuid, text) from public, anon;
grant  execute on function public.set_chat_description(uuid, text) to authenticated;

commit;

-- ============================================================
-- للتحقق بعد التطبيق:
--   select public.mark_unread((select chat_id from public.chat_members limit 1));
--     -- لازم ترجع آخر seq - 1
--   select public.set_chat_description(
--     (select chat_id from public.chat_members limit 1), 'وصف تجريبي');
--   select id, description from public.chats limit 3;
--
-- ROLLBACK:
--   begin;
--   drop function if exists public.mark_unread(uuid);
--   drop function if exists public.set_chat_description(uuid, text);
--   alter table public.chats drop column if exists description;
--   commit;

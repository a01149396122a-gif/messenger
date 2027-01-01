-- patch_106_group_description.sql
-- وصف المجموعة. NOT APPLIED — للمراجعة والتطبيق.
--
-- عمود على chats + دالة بتسمح للأدمن/المالك بس. القراءة من الجدول مباشرة
-- (RLS العضوية زي الاسم)، والكتابة من الدالة.
--
-- ملاحظة: «تحديد كغير مقروء» كان هنا في الأول (mark_unread) واتشال:
-- تنزيل last_read_seq لورا بيخلّي علامة «تمت القراءة» عند الطرف التاني
-- ترجع «وصلت» تاني، لأن chat_read_ceiling بتقرا آخر رقم قراءة بتاعي.
-- الميزة بقت محلية على الجهاز (ManualUnreadStore) — الشارة ترجع عندي من
-- غير ما ألمس حاجة الطرف التاني.

begin;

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
--   select public.set_chat_description(
--     (select chat_id from public.chat_members limit 1), 'وصف تجريبي');
--   select id, description from public.chats limit 3;
--
-- ROLLBACK:
--   begin;
--   drop function if exists public.set_chat_description(uuid, text);
--   alter table public.chats drop column if exists description;
--   commit;

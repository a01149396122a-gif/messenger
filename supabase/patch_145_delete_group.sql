-- patch_145_delete_group.sql
-- حذف المجموعة للجميع (المالك بس). NOT APPLIED — الملف بس، للمراجعة
-- والتطبيق من وكيل Supabase.
--
-- المشكلة: مفيش أي دالة بتقفل مجموعة. الموجود «مغادرة» بس، ودي بتشيل
-- عضو واحد. يعني المالك ما يقدرش ينهي مجموعة اتعملت بالغلط أو انتهت.
--
-- الحل:
--   * `delete_chat(p_chat)` — المالك بس، ومجموعة بس:
--       ١) رسالة نظام «حذف المجموعة» (بتوصل اللي فاتح الشات دلوقتي).
--       ٢) حذف ناعم: `chats.deleted_at = now()` — الصف والرسايل بتفضل
--          في القاعدة للمراجعة، بس المحادثة بتختفي من كل القوايم.
--       ٣) حذف صفوف `chat_members` — ده اللي بيخلي `chat_list` (inner join
--          على العضوية) ماترجّعش المحادثة، والـtrigger الموجود
--          `chat_members_removed` بيبعت حدث `member_removed` على قناة
--          المحادثة، فأي شاشة مفتوحة عند أي عضو بتقفل زي ما لو اتشال.
--   * `chat_can_delete(p_chat)` — قراءة بس، true لو المستدعي مالك مجموعة
--     لسه ما اتحذفتش. **وهي كمان فحص وجود الميزة**: لو الدالة مش موجودة
--     (الترحيل ما اتطبّقش)، الكلاينت بيخفي بند «حذف المجموعة».
--
-- **الحذف نهائي من ناحية الاستخدام**: بعد النداء مفيش رجوع، ومفيش
-- استرجاع للأعضاء (الصفوف بتتمسح). ده مقصود — واتساب نفس الشيء.
--
-- آمن يتشغّل أكتر من مرة: `add column if not exists` + `create or replace`،
-- والنداء التاني على محادثة محذوفة بيرمي `chat not found`.

begin;

-- ------------------------------------------------------------
-- ١) عمود الحذف الناعم على المحادثة
-- ------------------------------------------------------------
alter table public.chats
  add column if not exists deleted_at timestamptz;

comment on column public.chats.deleted_at is
  'وقت حذف المالك للمجموعة (patch_145). null = موجودة. الحذف ناعم: '
  'الصف والرسايل بتفضل، والعضوية بتتشال فالمحادثة بتختفي من القوايم.';

-- ------------------------------------------------------------
-- ٢) رسالة النظام (نفس تعريف patch_107)
-- ------------------------------------------------------------
create or replace function public.post_group_system_message(
  p_chat  uuid,
  p_actor uuid,
  p_text  text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_chat is null or p_actor is null then
    return;
  end if;
  if coalesce(trim(p_text), '') = '' then
    return;
  end if;

  perform set_config('app.system_message', 'on', true);
  insert into public.messages (chat_id, sender_id, content, type)
  values (p_chat, p_actor, left(trim(p_text), 4000), 'system');
  perform set_config('app.system_message', 'off', true);
exception when others then
  perform set_config('app.system_message', 'off', true);
  raise warning 'group system message failed for chat %: %', p_chat, sqlerrm;
end;
$$;

revoke execute on function public.post_group_system_message(uuid, uuid, text)
  from public, anon, authenticated;

-- ------------------------------------------------------------
-- ٣) فحص وجود الميزة + صلاحية العرض
-- ------------------------------------------------------------
create or replace function public.chat_can_delete(p_chat uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    exists (
      select 1
        from public.chats c
        join public.chat_members m
          on m.chat_id = c.id and m.user_id = (select auth.uid())
       where c.id = p_chat
         and c.type = 'group'
         and c.deleted_at is null
         and m.role = 'owner'
    ),
    false
  );
$$;

revoke execute on function public.chat_can_delete(uuid) from public, anon;
grant  execute on function public.chat_can_delete(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٤) الحذف
-- ------------------------------------------------------------
create or replace function public.delete_chat(p_chat uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me   uuid := (select auth.uid());
  v_type text;
  v_del  timestamptz;
  v_role text;
begin
  if v_me is null then raise exception 'not signed in'; end if;

  select c.type, c.deleted_at into v_type, v_del
    from public.chats c
   where c.id = p_chat
   for update;
  if v_type is null or v_del is not null then raise exception 'chat not found'; end if;
  if v_type <> 'group' then raise exception 'groups only'; end if;

  select m.role into v_role
    from public.chat_members m
   where m.chat_id = p_chat and m.user_id = v_me;
  if v_role is distinct from 'owner' then raise exception 'only the owner can do that'; end if;

  -- ١) سطر الوداع: بيوصل اللي فاتح المحادثة دلوقتي قبل ما العضوية تتشال.
  perform public.post_group_system_message(p_chat, v_me, 'حذف المجموعة');

  -- ٢) الحذف الناعم للمحادثة نفسها.
  update public.chats set deleted_at = now() where id = p_chat;

  -- ٣) العضوية: ده اللي بيخفيها من القوايم وبيقفل الشاشات المفتوحة
  --    (الـtrigger chat_members_removed بيبعت member_removed).
  delete from public.chat_members where chat_id = p_chat;
end;
$$;

revoke execute on function public.delete_chat(uuid) from public, anon;
grant  execute on function public.delete_chat(uuid) to authenticated;

commit;

-- ============================================================
-- للتحقق بعد التطبيق (قراءة بس):
--
--   -- ١) الدالتين موجودين
--   select to_regprocedure('public.delete_chat(uuid)') as fn,
--          to_regprocedure('public.chat_can_delete(uuid)') as probe;
--
--   -- ٢) المالك: true. الأدمن/العضو: false
--   select public.chat_can_delete('<chat-uuid>'::uuid);
--
--   -- ٣) الحذف، وبعدها المحادثة اختفت من القايمة ومفيش أعضاء
--   select public.delete_chat('<chat-uuid>'::uuid);
--   select count(*) from public.chat_list where id = '<chat-uuid>'::uuid;
--   select count(*) from public.chat_members where chat_id = '<chat-uuid>'::uuid;
--   select deleted_at from public.chats where id = '<chat-uuid>'::uuid;
--
--   -- ٤) نداء من غير المالك لازم يفشل
--   select public.delete_chat('<chat-uuid>'::uuid);
-- ============================================================

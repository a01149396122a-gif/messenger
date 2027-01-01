-- patch_144_transfer_ownership.sql
-- تسليم ملكية المجموعة. NOT APPLIED — الملف بس، للمراجعة والتطبيق من وكيل
-- Supabase.
--
-- المشكلة: `set_member_role` بترفض أي تغيير على المالك
-- (`cannot change an owner`)، ومفيش أي دالة تانية بتحوّل الملكية. يعني
-- مالك المجموعة عالق: ما يقدرش يمشي من غير ما يبقى فيه مالك، وما يقدرش
-- يسلّم لحد.
--
-- الحل:
--   * `transfer_chat_ownership(p_chat, p_user)` — المالك بس، والعضو الهدف
--     لازم يكون عضو في المجموعة. التغييرين في transaction واحدة: الهدف
--     بيبقى `owner` والمالك القديم بيبقى `admin` (زي واتساب: مش بيسيب
--     المجموعة، بينزل أدمن).
--   * رسالة نظام في المحادثة («سلّم ملكية المجموعة لـ فلان»).
--   * `chat_can_transfer_ownership(p_chat)` — قراءة بس، true لو المستدعي
--     مالك مجموعة. **وهي كمان فحص وجود الميزة**: لو الدالة مش موجودة
--     (الترحيل ما اتطبّقش)، الكلاينت بيخفي بند «تسليم ملكية المجموعة».
--
-- آمن يتشغّل أكتر من مرة: `create or replace` بس، ومفيش أعمدة ولا جداول.

begin;

-- ------------------------------------------------------------
-- ١) رسالة النظام (نفس تعريف patch_107)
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
-- ٢) فحص وجود الميزة + صلاحية العرض
-- ------------------------------------------------------------
create or replace function public.chat_can_transfer_ownership(p_chat uuid)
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
         and m.role = 'owner'
    ),
    false
  );
$$;

revoke execute on function public.chat_can_transfer_ownership(uuid)
  from public, anon;
grant  execute on function public.chat_can_transfer_ownership(uuid)
  to authenticated;

-- ------------------------------------------------------------
-- ٣) التسليم
-- ------------------------------------------------------------
create or replace function public.transfer_chat_ownership(
  p_chat uuid,
  p_user uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me     uuid := (select auth.uid());
  v_type   text;
  v_my     text;
  v_target text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if p_user is null then raise exception 'user not found'; end if;
  if p_user = v_me then raise exception 'cannot transfer to yourself'; end if;

  -- قفل المحادثة: تسليمين في نفس اللحظة ما يخلّوش مالكين.
  select c.type into v_type from public.chats c where c.id = p_chat for update;
  if v_type is null then raise exception 'chat not found'; end if;
  if v_type <> 'group' then raise exception 'groups only'; end if;

  select m.role into v_my
    from public.chat_members m
   where m.chat_id = p_chat and m.user_id = v_me;
  if v_my is distinct from 'owner' then raise exception 'only the owner can do that'; end if;

  select m.role into v_target
    from public.chat_members m
   where m.chat_id = p_chat and m.user_id = p_user;
  if v_target is null then raise exception 'not a member'; end if;

  update public.chat_members
     set role = 'admin'
   where chat_id = p_chat and user_id = v_me;

  update public.chat_members
     set role = 'owner'
   where chat_id = p_chat and user_id = p_user;

  perform public.post_group_system_message(
    p_chat,
    v_me,
    'سلّم ملكية المجموعة لـ ' || public.group_member_name(p_user)
  );
end;
$$;

revoke execute on function public.transfer_chat_ownership(uuid, uuid)
  from public, anon;
grant  execute on function public.transfer_chat_ownership(uuid, uuid)
  to authenticated;

commit;

-- ============================================================
-- للتحقق بعد التطبيق (قراءة بس):
--
--   -- ١) الدالتين موجودين
--   select to_regprocedure('public.transfer_chat_ownership(uuid,uuid)') as fn,
--          to_regprocedure('public.chat_can_transfer_ownership(uuid)') as probe;
--
--   -- ٢) المالك: true. الأدمن: false
--   select public.chat_can_transfer_ownership('<chat-uuid>'::uuid);
--
--   -- ٣) التسليم، وبعدها الأدوار
--   select public.transfer_chat_ownership('<chat-uuid>'::uuid, '<user-uuid>'::uuid);
--   select user_id, role from public.chat_members
--    where chat_id = '<chat-uuid>'::uuid order by role;
--
--   -- ٤) نداء من غير المالك لازم يفشل
--   select public.transfer_chat_ownership('<chat-uuid>'::uuid, '<user-uuid>'::uuid);
-- ============================================================

-- ============================================================
--  patch_154 — تعديل الرسالة و«حذف للجميع» بقوا RPCs
-- ============================================================
-- ليه: الكلاينت بيعمل `update public.messages` مباشرة (تعديل، وحذف للجميع)،
-- لكن `authenticated` عنده **SELECT بس** على messages وchats
-- (`relacl: authenticated=r`)، فالمسارين بيرجعوا 42501 permission denied.
-- وكمان `tg_guard_message_update` مش security definer، فحتى لو الصلاحية
-- اتظبطت كان التريجر هيفشل وهو بيحدّث chats.
--
-- القرار: مفيش `grant update on messages`، ومفيش تغيير في التريجر. الكتابة
-- بقت من RPCs security definer بتتحقق بنفسها من الصلاحية.
--
-- الحدود الزمنية (من نفس المصدر اللي الكلاينت بيقرا منه):
--   public.app_remote_config → global.limits.edit_window_seconds      (افتراضي 900)
--   public.app_remote_config → global.limits.delete_everyone_seconds  (افتراضي 3600)
-- والمقارنة `<` زي الكلاينت بالظبط: عند الثانية 900 بالظبط النافذة قفلت.
-- مفيش جدول تاريخ تعديلات في المخطط، و`edited_at` بيتحط من التريجر.
--
-- التراجع: patch_154_edit_and_delete_rpcs_ROLLBACK.sql
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) تعديل الرسالة
-- ------------------------------------------------------------
-- بيرجّع true لو الرسالة بقت بالنص الجديد (أو كانت بالنص ده أصلًا).
-- بيرجّع false لو الرسالة مش موجودة.
-- بيرمي استثناء لو: مش مسجّل دخول / الحساب مش مسموح / مش كاتب الرسالة /
-- الرسالة محذوفة / مش رسالة نصية / النص فاضي / النافذة الزمنية قفلت /
-- عدّى حد المحاولات.
create or replace function public.edit_message(p_id uuid, p_content text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me     uuid := (select auth.uid());
  v_msg    public.messages%rowtype;
  v_window integer;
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
  if not private.bump_rate('editmsg:' || v_me::text, 60, interval '1 minute') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  select * into v_msg from public.messages where id = p_id;
  if not found then
    return false;
  end if;

  if v_msg.sender_id <> v_me then
    raise exception 'only the author can edit' using errcode = '42501';
  end if;
  if v_msg.deleted_at is not null then
    raise exception 'message already deleted' using errcode = '22023';
  end if;
  if v_msg.type <> 'text' then
    raise exception 'only text messages can be edited' using errcode = '22023';
  end if;
  if coalesce(btrim(p_content), '') = '' then
    raise exception 'empty content' using errcode = '22023';
  end if;

  select coalesce((payload #>> '{limits,edit_window_seconds}')::int, 900)
    into v_window
    from public.app_remote_config
   where config_key = 'global';
  v_window := coalesce(v_window, 900);

  if extract(epoch from (now() - v_msg.created_at)) >= v_window then
    raise exception 'edit window closed' using errcode = '22023';
  end if;

  if p_content = v_msg.content then
    return true;
  end if;

  update public.messages
     set content = p_content
   where id = p_id;

  return true;
end;
$$;

revoke all on function public.edit_message(uuid, text) from public, anon;
grant execute on function public.edit_message(uuid, text) to authenticated;

-- ------------------------------------------------------------
-- ٢) حذف للجميع
-- ------------------------------------------------------------
-- بيرجّع true لو الرسالة اتحذفت في النداء ده.
-- بيرجّع false لو الرسالة مش موجودة أو محذوفة بالفعل.
-- بيرمي استثناء لو: مش مسجّل دخول / الحساب مش مسموح / مش كاتب الرسالة
-- ومش مشرف على المحادثة / النافذة الزمنية قفلت (للكاتب) / عدّى حد المحاولات.
--
-- المشرف على مجموعة يقدر يحذف رسالة غيره (زي `messages_soft_delete_moderator`)
-- ومن غير نافذة زمنية — دي سلطة مش نافذة.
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

  -- سلطة المشرف على رسالة حد تاني: في المجموعات بس. في الفردية العضو
  -- 'owner' في القاعدة لكن الكلاينت بيمنع الحذف ده (isGroup && isAdmin)،
  -- فنفس المنع هنا.
  select (c.type = 'group') into v_is_group
    from public.chats c where c.id = v_msg.chat_id;
  v_is_admin := coalesce(v_is_group, false) and public.chat_is_admin(v_msg.chat_id);

  if v_msg.sender_id <> v_me and not v_is_admin then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  -- النافذة الزمنية على رسالتك إنت بس.
  if v_msg.sender_id = v_me then
    select coalesce((payload #>> '{limits,delete_everyone_seconds}')::int, 3600)
      into v_window
      from public.app_remote_config
     where config_key = 'global';
    v_window := coalesce(v_window, 3600);

    if extract(epoch from (now() - v_msg.created_at)) >= v_window then
      raise exception 'delete window closed' using errcode = '22023';
    end if;
  end if;

  update public.messages
     set deleted_at = now()
   where id = p_id;

  return true;
end;
$$;

revoke all on function public.delete_message_for_everyone(uuid) from public, anon;
grant execute on function public.delete_message_for_everyone(uuid) to authenticated;

commit;

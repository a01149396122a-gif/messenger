-- patch_207: «حذف للجميع» بيمسح المحتوى فعلًا من القاعدة
-- ============================================================
-- المشكلة المقيسة (٢ يناير، محاكاة دور عضو حقيقي):
--   set local role authenticated; select ... from public.messages;
--   all_visible_rows = 281 · soft_deleted_visible_rows = 16
--   soft_deleted_with_text = 16
-- يعني أي عضو في الشات كان بيقرا **نص** الرسالة اللي اتقال عنها «اتمسحت
-- للجميع» من الـAPI مباشرة. الصف كان بيتخفي في الواجهة بس.
--
-- الإصلاح هنا: وقت الحذف، المحتوى نفسه بيتبدّل في القاعدة. الصف بيفضل
-- موجود (deleted_at) عشان الفقاعة تعرض «تم حذف هذه الرسالة» زي واتساب،
-- لكن مفيش نص ولا بيانات ميديا تتسرب.
--
-- **ليه مغيرناش سياسة القراءة (`messages_select_member`) كمان:**
-- لأن إخفاء الصف بالكامل بيكسر الـplaceholder (العميل بيقرا deleted_at
-- عشان يرسم «تم حذف هذه الرسالة») وبيسيب فجوة في seq تخلّي العدّاد
-- والقايمة يبوظوا — نفس عيلة «رسايل اختفت» اللي بنصلحها. المحتوى الفاضي
-- بيحقق نفس الغرض الأمني من غير كسر العرض.
-- ============================================================

begin;

-- ---------- ١) الدالة: بتمسح المحتوى مش بتعلّم بس ----------
CREATE OR REPLACE FUNCTION public.delete_message_for_everyone(p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me       uuid := (select auth.uid());
  v_msg      public.messages%rowtype;
  v_window   integer;
  v_is_admin boolean;
  v_is_group boolean;
  v_path     text;
  v_shared   integer;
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
    perform private.raise_rate_limited(60);
  end if;

  select * into v_msg from public.messages where id = p_id;
  if not found then
    return false;
  end if;

  if v_msg.deleted_at is not null then
    delete from public.message_reactions where message_id = p_id;
    return false;
  end if;

  select (c.type = 'group') into v_is_group
    from public.chats c where c.id = v_msg.chat_id;
  v_is_admin := coalesce(v_is_group, false) and public.chat_is_admin(v_msg.chat_id);

  if v_msg.sender_id <> v_me and not v_is_admin then
    raise exception 'not allowed' using errcode = '42501';
  end if;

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

  v_path := coalesce(
    nullif(v_msg.metadata ->> 'path', ''),
    case when v_msg.content ~ '^(chat|status|avatar)/' then v_msg.content end
  );

  -- **جوهر الإصلاح**: النص والميديا بيتمسحوا من الصف نفسه. اللي بيفضل
  -- هو الهيكل (id, seq, sender, created_at, deleted_at) عشان الترتيب
  -- والـplaceholder يشتغلوا.
  -- **القيد الحيّ** (مختلف عن اللي في الريبو):
  --   sticker → char_length = 0 بالظبط
  --   voice   → <= 4000
  --   غيره    → بين 1 و 4000
  -- فالتعبير لازم يفرّق: ستيكر '' والباقي ' '. أي تعبير واحد للكل بيفشل
  -- على أحد النوعين (23514).
  update public.messages
     set deleted_at = now(),
         content    = case when type = 'sticker' then '' else ' ' end,
         type       = 'text',
         metadata   = coalesce(metadata, '{}'::jsonb)
                      - 'path' - 'thumb' - 'name' - 'size' - 'mime'
                      - 'duration' - 'width' - 'height' - 'waveform'
                      - 'sha256' - 'reply_snapshot'
   where id = p_id;

  delete from public.message_reactions where message_id = p_id;

  update public.messages
     set metadata = jsonb_set(metadata, '{reply_snapshot,preview}', '"رسالة محذوفة"'::jsonb, true)
   where metadata -> 'reply_snapshot' ->> 'id' = p_id::text
     and id <> p_id;

  if v_path is not null and v_path not like 'assets/%' then
    select count(*) into v_shared
      from public.messages m2
     where m2.deleted_at is null
       and m2.id <> p_id
       and (m2.metadata ->> 'path' = v_path or m2.metadata ->> 'thumb' = v_path);

    if v_shared = 0 then
      insert into public.media_deletion_queue (path, chat_id, reason)
      values (v_path, v_msg.chat_id, 'deleted_for_everyone')
      on conflict (path) do nothing;

      begin
        perform private.dispatch_media_deletions(50);
      exception when others then
        raise warning 'media delete dispatch failed: %', sqlerrm;
      end;
    end if;
  end if;

  return true;
end;
$function$;

revoke all on function public.delete_message_for_everyone(p_id uuid) from public, anon;
grant execute on function public.delete_message_for_everyone(p_id uuid) to authenticated;

-- ---------- ٢) الصفوف القديمة: تنظيف الـ٥٠ المحذوفة قبل كده ----------
-- الدالة الجديدة بتحمي من هنا ورايح. الصفوف اللي اتحذفت قبلها لسه فيها
-- نص — ده اللي بيخلي التسريب حقيقي النهاردة مش بكرة.
--
-- **الـtrigger:** `tg_guard_message_update` بيرفض أي update على صف
-- `deleted_at is not null` ('message already deleted') — وهو ده بالظبط
-- اللي إحنا محتاجين نعمله. فبنعطّله حوالين التنضيف بس، جوه نفس المعاملة:
-- لو أي حاجة رمت، المعاملة كلها بترجع والـtrigger بيرجع شغال لوحده.
-- **مش `session_replication_role`** — ده بيعطّل كل التريجرات على كل الجداول.
alter table public.messages disable trigger messages_guard_update;

update public.messages
   set content  = case when type = 'sticker' then '' else ' ' end,
       metadata = '{}'::jsonb
 where deleted_at is not null
   and (
     (type = 'sticker' and content <> '')
     or (type <> 'sticker' and content <> ' ')
     or metadata <> '{}'::jsonb
   );

alter table public.messages enable trigger messages_guard_update;

-- ---------- ٣) التحقق ----------
-- المفروض يرجّع صفر:
--   select count(*) from public.messages
--    where deleted_at is not null
--      and ((type = 'sticker' and content <> '')
--        or (type <> 'sticker' and btrim(content) <> '')
--        or metadata ? 'path');
--   -- والـtrigger رجع شغال:
--   select tgenabled from pg_trigger where tgname = 'messages_guard_update';  -- 'O'

commit;

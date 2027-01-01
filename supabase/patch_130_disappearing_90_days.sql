-- patch_130_disappearing_90_days.sql
-- إضافة مدة ٩٠ يوم للرسائل المختفية (٧٧٧٦٠٠٠ ثانية) جنب ٢٤ ساعة و٧ أيام.
--
-- كل البنية موجودة في patch_086 (expires_at على الرسالة، RLS بتخفي المنتهي،
-- جوب private.purge_expired_messages بيمسح الصفوف والملفات). الباتش ده بيمدّ
-- مجموعة القيم المقبولة في مكانين بس: قيد الجدول، والتحقق جوه RPC.
--
-- الرجوع: patch_130_disappearing_90_days_ROLLBACK.sql

begin;

alter table public.chats drop constraint if exists chats_disappearing_valid;
alter table public.chats add constraint chats_disappearing_valid
  check (disappearing_seconds in (0, 86400, 604800, 7776000));

comment on column public.chats.disappearing_seconds is
  'مدة اختفاء الرسائل في المحادثة: 0 = مقفول، 86400 = ٢٤ ساعة، 604800 = ٧ أيام، 7776000 = ٩٠ يوم';

create or replace function public.set_chat_disappearing(p_chat uuid, p_seconds integer)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me      uuid := (select auth.uid());
  v_seconds integer := coalesce(p_seconds, 0);
  v_type    text;
  v_text    text;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;
  if v_seconds not in (0, 86400, 604800, 7776000) then
    raise exception 'مدة غير معروفة';
  end if;

  select type into v_type from public.chats where id = p_chat;
  if v_type is null then raise exception 'chat not found'; end if;

  if v_type = 'group' then
    if not public.chat_is_admin(p_chat) then
      raise exception 'الأدمن أو المالك بس يغيّر الإعداد ده';
    end if;
  else
    if not public.chat_can_write(p_chat) then
      raise exception 'مش مسموح';
    end if;
  end if;

  update public.chats
     set disappearing_seconds = v_seconds
   where id = p_chat;

  v_text := case v_seconds
    when 86400 then 'تم تشغيل الرسائل المختفية. الرسائل الجديدة هتختفي بعد ٢٤ ساعة من إرسالها.'
    when 604800 then 'تم تشغيل الرسائل المختفية. الرسائل الجديدة هتختفي بعد ٧ أيام من إرسالها.'
    when 7776000 then 'تم تشغيل الرسائل المختفية. الرسائل الجديدة هتختفي بعد ٩٠ يوم من إرسالها.'
    else 'تم إيقاف الرسائل المختفية. الرسائل الجديدة مش هتختفي.'
  end;

  perform set_config('app.system_message', 'on', true);
  insert into public.messages (chat_id, sender_id, content, type)
  values (p_chat, v_me, v_text, 'system');
  perform set_config('app.system_message', 'off', true);

  perform realtime.send(
    jsonb_build_object('chat_id', p_chat, 'seconds', v_seconds),
    'disappearing', 'chat:' || p_chat::text, false);

  return v_seconds;
end;
$$;

revoke all on function public.set_chat_disappearing(uuid, integer) from public;
revoke all on function public.set_chat_disappearing(uuid, integer) from anon;
grant execute on function public.set_chat_disappearing(uuid, integer) to authenticated;

commit;

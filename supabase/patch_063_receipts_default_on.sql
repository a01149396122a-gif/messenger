-- ⛔ SUPERSEDED — متشغّلش الملف ده.
--
-- اتكتب على أساس `private.settings_read_progress` و`private.settings_receipts_on`،
-- والجدولين دول **مش موجودين في الداتابيز اللايف**. تشغيله كان هيخلّي كل نداء
-- `mark_read` يرمي `relation does not exist` ويوقف إيصالات القراءة تمامًا،
-- وكمان بيشيل تحديث `last_delivered_seq` اللي جاي من patch_085.
--
-- البديل: `supabase/patch_063b_receipts_gate.sql`.

-- إيصالات القراءة مفعّلة افتراضيًا، زي أي ماسنجر.
--
-- قبل كده: أي مستخدم ملهوش صف في privacy_settings كان بيتعامل كأنه قافل
-- الإيصالات، فـ mark_read كانت بتحدّث private.settings_read_progress بس
-- وعمرها ما بتحدّث public.chat_members.last_read_seq — يعني العلامة عند
-- المرسل تفضل ✓ واحدة للأبد ومستحيل توصل ✓✓.
--
-- ده بيخلّي الافتراضي «مفعّل»، واللي عايز يخفي إيصالاته بيقفلها بنفسه من
-- الإعدادات (وده بيفضل شغال زي ما هو: committed off بيكسب).
begin;

create or replace function private.settings_receipts_on(p_owner uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select read_receipts from public.privacy_settings where user_id = p_owner), true);
$$;
revoke all on function private.settings_receipts_on(uuid) from public, anon, authenticated;

create or replace function public.mark_read(p_chat uuid, p_seq bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  viewer uuid := (select auth.uid());
  capped bigint;
  prior bigint;
  shared bigint;
  enabled boolean;
begin
  if viewer is null then raise exception 'not signed in'; end if;
  if not public.is_allowed(viewer) then raise exception 'invite_required'; end if;
  select c.seq, m.last_read_seq into capped, shared
    from public.chats c join public.chat_members m on m.chat_id = c.id
   where c.id = p_chat and m.user_id = viewer for update of m;
  if not found then raise exception 'not a member'; end if;
  -- Serializes writes with privacy toggles so a committed off setting wins.
  select s.read_receipts into enabled from public.privacy_settings s
    where s.user_id = viewer for share;
  select r.seq into prior from private.settings_read_progress r where r.chat_id = p_chat and r.user_id = viewer;
  prior := greatest(coalesce(prior,0), coalesce(shared,0));
  capped := least(capped, greatest(coalesce(p_seq,0),0));
  if capped <= prior then return prior; end if;
  insert into private.settings_read_progress(chat_id,user_id,seq) values (p_chat,viewer,capped)
    on conflict (chat_id,user_id) do update set seq = excluded.seq;
  -- enabled is null = مفيش صف تفضيل = الافتراضي مفعّل.
  if enabled is not false then
    update public.chat_members set last_read_seq = capped where chat_id = p_chat and user_id = viewer;
  end if;
  return capped;
end;
$$;
revoke all on function public.mark_read(uuid,bigint) from public, anon, authenticated;
grant execute on function public.mark_read(uuid,bigint) to authenticated;

commit;

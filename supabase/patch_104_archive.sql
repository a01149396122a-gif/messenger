-- patch_104_archive.sql
-- أرشفة المحادثات + كتم دائم. NOT APPLIED — للمراجعة والتطبيق من وكيل Supabase.
--
-- ١. الأرشفة شخصية زي الكتم والخلفية: بتتخزن على صف العضوية بتاعي أنا
--    (`chat_members.archived_at`)، فمش بتأثر على الطرف التاني. القايمة
--    الرئيسية بتخفي المؤرشفة، والرسايل بتوصل عادي (الأرشفة تنظيم مش كتم).
--
-- ٢. set_chat_mute كان بيسقّف كل كتم عند سنة (`now() + interval '365 days'`).
--    الكتم الدائم في التطبيق بيبعت 9999-12-31، فالسقف ده كان بيحوّله لكتم
--    سنة من غير ما التطبيق يعرف. الحل: أي تاريخ بعد سنة 9000 بيتخزن زي ما
--    هو (قيمة حقيقية بتتقرا في Dart عادي، مش 'infinity' اللي بتفشل في
--    DateTime.parse). باقي المدد زي ما هي بسقف السنة.
--
-- ملاحظة تنفيذ: my_chat_flags() بترجع أعمدة زيادة، و Postgres بيرفض
-- create or replace لو نوع الإرجاع اتغيّر (42P13) — فبنعمل drop الأول
-- (نفس اللي اتعمل في patch_024).

begin;

-- ---------- ١) عمود الأرشفة ----------
alter table public.chat_members
  add column if not exists archived_at timestamptz;

comment on column public.chat_members.archived_at is
  'وقت أرشفة العضو للمحادثة. null = مش مؤرشفة. شخصي: مش بيتشارك.';

-- فلتر القايمة بيدوّر على المؤرشفة/غير المؤرشفة لكل مستخدم.
create index if not exists chat_members_user_archived_idx
  on public.chat_members (user_id, archived_at);

-- ---------- ٢) دالة الأرشفة ----------
create or replace function public.set_chat_archived(p_chat uuid, p_archived boolean)
returns timestamptz
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_out timestamptz;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  update public.chat_members
     set archived_at = case when p_archived then now() else null end
   where chat_id = p_chat and user_id = v_me
  returning archived_at into v_out;

  return v_out;
end;
$$;

revoke execute on function public.set_chat_archived(uuid, boolean) from public, anon;
grant  execute on function public.set_chat_archived(uuid, boolean) to authenticated;

-- ---------- ٣) الكتم الدائم ----------
create or replace function public.set_chat_mute(p_chat uuid, p_until timestamptz)
returns timestamptz
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me  uuid := (select auth.uid());
  v_out timestamptz;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  update public.chat_members
     set muted_until = case
           when p_until is null then null
           -- كتم دائم: التطبيق بيبعت 9999-12-31. بنقبله زي ما هو.
           when p_until >= '9000-01-01'::timestamptz then p_until
           -- باقي المدد: سقف سنة زي الأول.
           else least(greatest(p_until, now()), now() + interval '365 days')
         end
   where chat_id = p_chat and user_id = v_me
  returning muted_until into v_out;

  return v_out;
end;
$$;

revoke execute on function public.set_chat_mute(uuid, timestamptz) from public, anon;
grant  execute on function public.set_chat_mute(uuid, timestamptz) to authenticated;

-- ---------- ٤) my_chat_flags بترجّع الأرشفة كمان ----------
drop function if exists public.my_chat_flags();

create or replace function public.my_chat_flags()
returns table (
  chat_id uuid,
  muted_until timestamptz,
  pinned_at timestamptz,
  wallpaper jsonb,
  archived_at timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select cm.chat_id, cm.muted_until, cm.pinned_at, cm.wallpaper, cm.archived_at
    from public.chat_members cm
   where cm.user_id = (select auth.uid());
$$;

revoke execute on function public.my_chat_flags() from public, anon;
grant  execute on function public.my_chat_flags() to authenticated;

commit;

-- ============================================================
-- للتحقق بعد التطبيق:
--   select column_name, data_type from information_schema.columns
--    where table_name = 'chat_members' and column_name = 'archived_at';
--   select * from public.my_chat_flags() limit 5;
--   select public.set_chat_mute((select chat_id from public.chat_members limit 1),
--                               '9999-12-31'::timestamptz);
--     -- لازم ترجع 9999-12-31 (مش now() + 365 days)
--
-- ROLLBACK (لو احتاجنا):
--   begin;
--   drop function if exists public.my_chat_flags();
--   create or replace function public.my_chat_flags()
--   returns table (chat_id uuid, muted_until timestamptz, pinned_at timestamptz, wallpaper jsonb)
--   language sql stable security invoker set search_path = public, pg_temp
--   as $$ select cm.chat_id, cm.muted_until, cm.pinned_at, cm.wallpaper
--            from public.chat_members cm where cm.user_id = (select auth.uid()); $$;
--   grant execute on function public.my_chat_flags() to authenticated;
--   drop function if exists public.set_chat_archived(uuid, boolean);
--   alter table public.chat_members drop column if exists archived_at;
--   commit;

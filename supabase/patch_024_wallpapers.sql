-- patch_024b_wallpapers.sql
-- Per-user chat wallpapers. NOT APPLIED — for review and application by the Supabase agent.
--
--
-- APPLIED variant: patch_024 as sent could not run - it changed my_chat_flags()'s return
-- type with create or replace, which Postgres refuses (42P13). One `drop function if exists`
-- was added before it; nothing else changed.
-- Model (WhatsApp's): the wallpaper is MY choice for a chat, stored on my own
-- chat_members row, so it never changes what the other person sees.
--
-- Value kinds:
--   * small JSON preset/solid/gradient/doodle (~80 bytes) — synced across devices;
--   * {"kind":"custom_local","sha256":"...","dim":0.55} — the photo stays on the
--     device (no upload, no egress), only the marker is synced;
--   * null = inherit the app default (OLED black).
--
-- Additive: one nullable column, one RPC, and my_chat_flags() gains a column.

begin;

alter table public.chat_members
  add column if not exists wallpaper jsonb;

-- إعداد صغير (مش ملف). الصورة نفسها محلية.
alter table public.chat_members
  drop constraint if exists chat_members_wallpaper_size;
alter table public.chat_members
  add constraint chat_members_wallpaper_size
  check (wallpaper is null or pg_column_size(wallpaper) <= 2048);

create or replace function public.set_chat_wallpaper(p_chat uuid, p_wallpaper jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me uuid := (select auth.uid());
begin
  if v_me is null then raise exception 'not signed in'; end if;

  if p_wallpaper is not null then
    if jsonb_typeof(p_wallpaper) <> 'object' then
      raise exception 'إعداد الخلفية مش صحيح';
    end if;
    if (p_wallpaper ->> 'kind') is null then
      raise exception 'إعداد الخلفية مش صحيح';
    end if;
    if pg_column_size(p_wallpaper) > 2048 then
      raise exception 'إعداد الخلفية كبير';
    end if;
  end if;

  update public.chat_members
     set wallpaper = p_wallpaper
   where chat_id = p_chat
     and user_id = v_me;

  if not found then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  return p_wallpaper;
end;
$$;

revoke execute on function public.set_chat_wallpaper(uuid, jsonb) from public, anon;
grant  execute on function public.set_chat_wallpaper(uuid, jsonb) to authenticated;

-- لازم drop قبل الإضافة: create or replace مش بيقدر يغيّر نوع الإرجاع
-- (ERROR 42P13: cannot change return type of existing function).
drop function if exists public.my_chat_flags();

create or replace function public.my_chat_flags()
returns table (
  chat_id uuid,
  muted_until timestamptz,
  pinned_at timestamptz,
  wallpaper jsonb
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select cm.chat_id, cm.muted_until, cm.pinned_at, cm.wallpaper
    from public.chat_members cm
   where cm.user_id = (select auth.uid());
$$;

revoke execute on function public.my_chat_flags() from public, anon;
grant  execute on function public.my_chat_flags() to authenticated;

commit;

-- للتحقق بعد التطبيق:
--   select column_name from information_schema.columns
--    where table_name = 'chat_members' and column_name = 'wallpaper';   -- صف واحد
--   select * from public.my_chat_flags() limit 3;                        -- فيه عمود wallpaper
--   select public.set_chat_wallpaper('<chat uuid>', '{"kind":"solid","color":"#101010"}'::jsonb);

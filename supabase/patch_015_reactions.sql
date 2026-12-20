-- patch_015_reactions.sql
-- Reactions had no write path: authenticated has no UPDATE privilege on messages.metadata,
-- so a reaction could not be written by anyone (found by the API end-to-end run).
-- This adds a proper table + one RPC instead of widening message update rights.

create table if not exists public.message_reactions (
  message_id uuid not null references public.messages (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  emoji      text not null check (char_length(emoji) between 1 and 16),
  created_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create index if not exists message_reactions_msg_idx on public.message_reactions (message_id);

alter table public.message_reactions enable row level security;
revoke all on public.message_reactions from anon, authenticated;
grant select on public.message_reactions to authenticated;

drop policy if exists message_reactions_select_member on public.message_reactions;
create policy message_reactions_select_member on public.message_reactions
  for select to authenticated
  using (
    exists (
      select 1
        from public.messages m
        join public.chat_members cm on cm.chat_id = m.chat_id
       where m.id = message_reactions.message_id
         and cm.user_id = (select auth.uid())
    )
  );

create or replace function public.toggle_reaction(p_message uuid, p_emoji text)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := (select auth.uid());
  v_chat  uuid;
  v_emoji text := nullif(btrim(coalesce(p_emoji, '')), '');
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_verified() then raise exception 'لازم تأكد إيميلك الأول'; end if;

  select chat_id into v_chat
    from public.messages
   where id = p_message and deleted_at is null;
  if v_chat is null then raise exception 'الرسالة مش موجودة'; end if;

  if not exists (select 1 from public.chat_members where chat_id = v_chat and user_id = v_me) then
    raise exception 'انت مش عضو في المحادثة دي';
  end if;

  if v_emoji is null then
    delete from public.message_reactions where message_id = p_message and user_id = v_me;
    return null;
  end if;

  if char_length(v_emoji) > 16 then raise exception 'إيموجي طويل'; end if;

  insert into public.message_reactions (message_id, user_id, emoji)
  values (p_message, v_me, v_emoji)
  on conflict (message_id, user_id)
  do update set emoji = excluded.emoji, created_at = now();

  return v_emoji;
end;
$$;

revoke execute on function public.toggle_reaction(uuid, text) from public, anon;
grant  execute on function public.toggle_reaction(uuid, text) to authenticated;

do $$
begin
  alter publication supabase_realtime add table public.message_reactions;
exception
  when duplicate_object then null;
  when undefined_object then null;
end $$;

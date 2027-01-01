-- Server-side receipts: private unread progress is independent of shared receipts.
-- Confirm exact live view definition and access rules in staging before applying.
begin;

create table if not exists private.settings_read_progress (
  chat_id uuid not null,
  user_id uuid not null,
  seq bigint not null check (seq >= 0),
  primary key(chat_id, user_id),
  foreign key(chat_id, user_id) references public.chat_members(chat_id, user_id) on delete cascade
);
alter table private.settings_read_progress enable row level security;
revoke all on private.settings_read_progress from public, anon, authenticated;

create or replace function private.settings_receipts_on(p_owner uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select read_receipts from public.privacy_settings where user_id = p_owner), false);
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
  if enabled is true then
    update public.chat_members set last_read_seq = capped where chat_id = p_chat and user_id = viewer;
  end if;
  return capped;
end;
$$;
revoke all on function public.mark_read(uuid,bigint) from public, anon, authenticated;
grant execute on function public.mark_read(uuid,bigint) to authenticated;

-- Preserve safe column grants and revoke raw reads of the shared counter.
do $$
declare cols text;
begin
  select string_agg(quote_ident(attname), ', ' order by attnum) into cols
    from pg_catalog.pg_attribute
   where attrelid = 'public.chat_members'::regclass and attnum > 0 and not attisdropped
     and attname <> 'last_read_seq'
     and has_column_privilege('authenticated', 'public.chat_members', attname, 'select');
  revoke select on public.chat_members from public, anon, authenticated;
  revoke select(last_read_seq), update(last_read_seq) on public.chat_members from public, anon, authenticated;
  if cols is not null then execute 'grant select (' || cols || ') on public.chat_members to authenticated'; end if;
  if has_column_privilege('authenticated', 'public.chat_members', 'last_read_seq', 'select')
    or has_column_privilege('authenticated', 'public.chat_members', 'last_read_seq', 'update') then
    raise exception 'Unexpected inherited receipt privileges: reconcile before deployment';
  end if;
end $$;

create or replace function public.settings_own_read_progress(p_chat uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select greatest(m.last_read_seq, coalesce(r.seq,0))
    from public.chat_members m
    left join private.settings_read_progress r using(chat_id,user_id)
    where m.chat_id = p_chat and m.user_id = (select auth.uid())
      and public.is_allowed((select auth.uid()));
$$;

create or replace function public.settings_visible_receipt(p_chat uuid,p_owner uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select m.last_read_seq from public.chat_members m
   where m.chat_id = p_chat and m.user_id = p_owner
     and public.is_allowed((select auth.uid()))
     and public.is_chat_member(p_chat)
     and private.settings_receipts_on(m.user_id);
$$;
revoke all on function public.settings_own_read_progress(uuid), public.settings_visible_receipt(uuid,uuid) from public, anon, authenticated;
grant execute on function public.settings_own_read_progress(uuid), public.settings_visible_receipt(uuid,uuid) to authenticated;

create or replace function public.tg_read_receipt()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_member uuid;
begin
  if new.last_read_seq is distinct from old.last_read_seq then

    -- القفل: صاحب القراءة قافل علامات القراءة → مفيش بث خالص.
    if not private.settings_receipts_on(new.user_id) then
      return null;
    end if;

    begin
      perform realtime.send(
        jsonb_build_object(
          'user_id', new.user_id,
          'chat_id', new.chat_id,
          'last_read_seq', new.last_read_seq
        ),
        'read_receipt',
        'chat:' || new.chat_id::text,
        true
      );
    exception when others then null;
    end;

    for v_member in
      select cm.user_id from public.chat_members cm where cm.chat_id = new.chat_id
    loop
      begin
        perform realtime.send(
          jsonb_build_object(
            'user_id', new.user_id,
            'chat_id', new.chat_id,
            'last_read_seq', new.last_read_seq
          ),
          'read_receipt',
          'user:' || v_member::text,
          true
        );
      exception when others then null;
      end;
    end loop;
  end if;
  return null;
end;
$$;

revoke execute on function public.tg_read_receipt() from public, anon, authenticated;

drop trigger if exists chat_members_read_receipt on public.chat_members;
create trigger chat_members_read_receipt
  after update of last_read_seq on public.chat_members
  for each row execute function public.tg_read_receipt();


-- Same chat_list column contract, joins, and clear behavior as patch_021.
-- Security invoker preserves existing chats/chat_members RLS in this view.
create or replace view public.chat_list with (security_invoker = true) as
select c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
       case when c.seq <= coalesce(m.cleared_seq,0) then ''::text else c.last_message_text end as last_message_text,
       c.last_message_at, c.last_sender_id, m.role as my_role,
       (select coalesce(json_agg(json_build_object(
         'user_id', cm.user_id, 'role', cm.role, 'username', p.username,
         'display_name', p.display_name, 'avatar_url', p.avatar_url,
         'last_read_seq', case when c.type = 'direct' then public.settings_visible_receipt(c.id,cm.user_id) end
       )), '[]'::json)
        from public.chat_members cm left join public.profiles_public p on p.id = cm.user_id
        where cm.chat_id = c.id) as members,
       progress.seq as my_last_read_seq,
       greatest(c.seq - coalesce(progress.seq,0),0) as unread_count,
       (select min(coalesce(public.settings_visible_receipt(c.id,cm2.user_id),0))
          from public.chat_members cm2 where cm2.chat_id = c.id and cm2.user_id <> (select auth.uid())) as group_min_read_seq
  from public.chats c join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid())
 cross join lateral (select public.settings_own_read_progress(c.id) as seq) progress;
commit;

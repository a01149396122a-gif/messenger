"""patch_109 contract against disposable PostgreSQL, not production.

Runs the real patch file against a stub that mirrors the live schema the
patch touches (public.chats / chat_members / messages / profiles, auth.uid(),
realtime.messages + realtime.topic()), then asserts the three contracts:

  1. presence topic authorization (presence:<chat uuid>, members only)
  2. pinned ordering read in one query
  3. unread anchor / first-unread seq / clear-aware count

Requires pgserver and psycopg2-binary (development only).
"""
import json
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import pgserver
import psycopg2

PATCH = Path(__file__).resolve().parents[1] / 'supabase' / 'patch_109_presence_and_list_flags.sql'
ROLLBACK = PATCH.with_name('patch_109_presence_and_list_flags_ROLLBACK.sql')

A = '11111111-1111-1111-1111-111111111111'
B = '22222222-2222-2222-2222-222222222222'
C = '33333333-3333-3333-3333-333333333333'
CHAT = '44444444-4444-4444-4444-444444444444'
CHAT2 = '66666666-6666-6666-6666-666666666666'

STUB = '''
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema auth;
create schema realtime;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$
  select (nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'sub')::uuid
$$;

create table realtime.messages(
  id bigserial primary key, topic text, extension text, event text,
  payload jsonb, private boolean default true, inserted_at timestamptz default now()
);
create function realtime.topic() returns text language sql stable as $$
  select current_setting('realtime.topic', true)
$$;

create table public.profiles(
  id uuid primary key references auth.users on delete cascade,
  username text, display_name text, avatar_url text, last_seen_at timestamptz
);
create table public.chats(
  id uuid primary key, type text, title text, photo_url text, direct_key text,
  seq bigint not null default 0, last_message_text text,
  last_message_at timestamptz, last_sender_id uuid,
  disappearing_seconds int not null default 0
);
create table public.chat_members(
  chat_id uuid references public.chats on delete cascade,
  user_id uuid references auth.users on delete cascade,
  role text not null default 'member',
  joined_at timestamptz not null default now(),
  muted_until timestamptz,
  last_read_seq bigint not null default 0,
  pinned_at timestamptz,
  cleared_seq bigint not null default 0,
  wallpaper text,
  archived_at timestamptz,
  last_delivered_seq bigint not null default 0,
  primary key(chat_id, user_id)
);
create table public.messages(
  id uuid primary key default gen_random_uuid(),
  chat_id uuid references public.chats on delete cascade,
  seq bigint not null, expires_at timestamptz, deleted_at timestamptz
);
create function public.is_chat_member(p_chat uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from public.chat_members
     where chat_id = p_chat and user_id = auth.uid()
  )
$$;

alter table public.chat_members enable row level security;
create policy chat_members_select_member on public.chat_members
  for select to authenticated using (public.is_chat_member(chat_id));

grant usage on schema public, auth to authenticated, anon;
grant select on public.profiles, public.chats to authenticated;
grant select on public.chat_members to authenticated;
grant execute on function public.is_chat_member(uuid) to authenticated;
'''

# The live view as it is today (pg_get_viewdef on 2026-12-21), so the test
# proves patch_109 only appends to it. patch_109 replaces it with the same
# body plus the new columns.
LIVE_VIEW = '''
create view public.chat_list with (security_invoker = true) as
select c.id, c.type, c.title, c.photo_url, c.direct_key, c.seq,
  case when c.seq <= coalesce(m.cleared_seq, 0) then ''::text
       when exists (select 1 from public.messages lm
                     where lm.chat_id = c.id and lm.seq = c.seq
                       and lm.expires_at is not null and lm.expires_at <= now())
       then ''::text else c.last_message_text end as last_message_text,
  c.last_message_at, c.last_sender_id, m.role as my_role,
  (select coalesce(json_agg(json_build_object(
     'user_id', cm.user_id, 'role', cm.role, 'username', p.username,
     'display_name', p.display_name, 'avatar_url', p.avatar_url,
     'last_read_seq', case when c.type = 'direct' then cm.last_read_seq else null end
   )), '[]'::json)
     from public.chat_members cm left join public.profiles p on p.id = cm.user_id
    where cm.chat_id = c.id) as members,
  m.last_read_seq as my_last_read_seq,
  greatest(c.seq - coalesce(m.last_read_seq, 0), 0) as unread_count,
  (select min(cm2.last_read_seq) from public.chat_members cm2
    where cm2.chat_id = c.id and cm2.user_id <> (select auth.uid())) as group_min_read_seq,
  c.disappearing_seconds
from public.chats c
join public.chat_members m on m.chat_id = c.id and m.user_id = (select auth.uid());
grant select on public.chat_list to authenticated;
'''


def run(cursor):
    def value(sql, *args):
        cursor.execute(sql, args)
        return cursor.fetchone()[0]

    def one(sql, *args):
        cursor.execute(sql, args)
        return cursor.fetchone()

    def role(uid=None):
        cursor.execute('reset role')
        cursor.execute(
            "select set_config('request.jwt.claims', %s, false)",
            (json.dumps({'sub': uid} if uid else {}),),
        )
        if uid:
            cursor.execute('set role authenticated')

    cursor.execute(STUB)
    cursor.execute(LIVE_VIEW)

    # Seed: two chats. A and B share the direct chat; A alone owns the group
    # chat, which A pins so ordering has something to prove. C is an outsider.
    cursor.executemany('insert into auth.users(id) values (%s)', [(A,), (B,), (C,)])
    cursor.executemany(
        'insert into public.profiles(id, username, display_name) values (%s,%s,%s)',
        [(A, 'alice', 'Alice'), (B, 'bob', 'Bob'), (C, 'cara', 'Cara')],
    )
    cursor.execute(
        "insert into public.chats(id,type,seq,last_message_text,last_message_at)"
        " values (%s,'direct',3,'آخر رسالة', now())", (CHAT,))
    cursor.execute(
        "insert into public.chats(id,type,title,seq,last_message_text,last_message_at)"
        " values (%s,'group','جروب',1,'أهلاً', now() - interval '1 hour')", (CHAT2,))
    cursor.executemany('insert into public.chat_members(chat_id,user_id) values (%s,%s)',
                       [(CHAT, A), (CHAT, B), (CHAT2, A)])
    cursor.executemany(
        'insert into public.messages(chat_id,seq) values (%s,%s)',
        [(CHAT, 1), (CHAT, 2), (CHAT, 3)],
    )

    # ---- apply the patch under test -------------------------------------
    cursor.execute(PATCH.read_text())

    # ---- 1) presence topic function ------------------------------------
    role(A)
    cursor.execute("select set_config('realtime.topic', %s, false)", ('presence:' + CHAT,))
    assert value('select public.realtime_topic_presence()') == CHAT, 'presence topic rejected'
    cursor.execute("select set_config('realtime.topic', %s, false)", ('chat:' + CHAT,))
    assert value('select public.realtime_topic_presence()') is None, 'chat topic leaked into presence'
    cursor.execute("select set_config('realtime.topic', %s, false)", ('presence:not-a-uuid',))
    assert value('select public.realtime_topic_presence()') is None, 'bad uuid should be null'
    cursor.execute("select set_config('realtime.topic', %s, false)", ('user:' + A,))
    assert value('select public.realtime_topic_presence()') is None, 'user topic leaked into presence'

    # ---- presence policies exist, and old ones are untouched ------------
    role(None)
    cursor.execute(
        "select polname, polcmd::text, coalesce(pg_get_expr(polqual, polrelid), ''),"
        " coalesce(pg_get_expr(polwithcheck, polrelid), '')"
        " from pg_policy where polrelid = 'realtime.messages'::regclass")
    policies = {name: (cmd, qual, check) for name, cmd, qual, check in cursor.fetchall()}
    assert set(policies) == {'chat_members_presence_read', 'chat_members_presence_track'}, policies
    read_cmd, read_qual, _ = policies['chat_members_presence_read']
    track_cmd, _, track_check = policies['chat_members_presence_track']
    assert read_cmd == 'r' and track_cmd == 'a', (read_cmd, track_cmd)
    for expr in (read_qual, track_check):
        assert "extension = 'presence'" in expr, expr
        assert 'is_chat_member' in expr and 'realtime_topic_presence' in expr, expr

    # ---- 2) pinned ordering + 3) unread anchor -------------------------
    cursor.execute('update public.chat_members set pinned_at = now()'
                   ' where chat_id = %s and user_id = %s', (CHAT2, A))

    role(A)
    cursor.execute(
        'select id, pinned_at, unread_count, my_last_read_seq, my_read_anchor_seq,'
        ' first_unread_seq, unread_after_clear'
        ' from public.chat_list'
        ' order by pinned_at desc nulls last, last_message_at desc')
    rows = cursor.fetchall()
    assert [r[0] for r in rows] == [CHAT2, CHAT], 'pinned chat must come first'
    assert rows[0][1] is not None, 'pinned_at missing for the pinned chat'
    assert rows[1][1] is None, 'unpinned chat must have null pinned_at'

    direct = rows[1]
    assert direct[2] == 3, ('unread_count must stay seq-last_read', direct[2])
    assert direct[3] == 0 and direct[4] == 0, direct[3:5]
    assert direct[5] == 1, ('first unread must be 1 when nothing was read', direct[5])
    assert direct[6] == 3, direct[6]

    # Read up to seq 1 → two new messages, divider anchor is 1.
    role(None)
    cursor.execute('update public.chat_members set last_read_seq = 1'
                   ' where chat_id = %s and user_id = %s', (CHAT, A))
    role(A)
    row = one('select unread_count, my_read_anchor_seq, first_unread_seq, unread_after_clear'
              ' from public.chat_list where id = %s', CHAT)
    assert row == (2, 1, 2, 2), row

    # Clearing the chat (cleared_seq = seq) zeroes the clear-aware count while
    # the legacy unread_count keeps its old meaning for older builds.
    role(None)
    cursor.execute('update public.chat_members set cleared_seq = 3, last_read_seq = 3'
                   ' where chat_id = %s and user_id = %s', (CHAT, A))
    role(A)
    row = one('select unread_count, my_read_anchor_seq, first_unread_seq, unread_after_clear'
              ' from public.chat_list where id = %s', CHAT)
    assert row == (0, 3, 0, 0), row

    # Mute/archive flags ride along in the same read.
    role(None)
    cursor.execute('update public.chat_members set muted_until = now() + interval \'1 hour\','
                   ' archived_at = now() where chat_id = %s and user_id = %s', (CHAT, A))
    role(A)
    row = one('select muted_until is not null, archived_at is not null'
              ' from public.chat_list where id = %s', CHAT)
    assert row == (True, True), row

    # ---- outsider sees nothing -----------------------------------------
    role(C)
    assert value('select count(*) from public.chat_list') == 0, 'non-member saw a chat row'

    # ---- old columns still there, in the same order ---------------------
    cursor.execute("select column_name from information_schema.columns"
                   " where table_schema='public' and table_name='chat_list'"
                   " order by ordinal_position")
    cols = [r[0] for r in cursor.fetchall()]
    expected_prefix = ['id', 'type', 'title', 'photo_url', 'direct_key', 'seq',
                       'last_message_text', 'last_message_at', 'last_sender_id',
                       'my_role', 'members', 'my_last_read_seq', 'unread_count',
                       'group_min_read_seq', 'disappearing_seconds']
    assert cols[:len(expected_prefix)] == expected_prefix, cols
    assert cols[len(expected_prefix):] == ['pinned_at', 'muted_until', 'archived_at',
                                          'my_read_anchor_seq', 'first_unread_seq',
                                          'unread_after_clear'], cols

    # ---- rollback puts everything back ---------------------------------
    role(None)
    cursor.execute(ROLLBACK.read_text())
    cursor.execute("select count(*) from pg_policy"
                   " where polrelid = 'realtime.messages'::regclass")
    assert cursor.fetchone()[0] == 0, 'rollback left presence policies behind'
    cursor.execute("select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace"
                   " where n.nspname = 'public' and p.proname = 'realtime_topic_presence'")
    assert cursor.fetchone()[0] == 0, 'rollback left the topic function behind'
    cursor.execute("select count(*) from pg_indexes"
                   " where schemaname = 'public' and indexname = 'chat_members_user_pinned_idx'")
    assert cursor.fetchone()[0] == 0, 'rollback left the pin index behind'
    cursor.execute("select column_name from information_schema.columns"
                   " where table_schema='public' and table_name='chat_list'"
                   " order by ordinal_position")
    assert [r[0] for r in cursor.fetchall()] == expected_prefix, 'rollback left extra columns'
    role(A)
    assert value('select count(*) from public.chat_list') == 2, 'chat_list broke after rollback'


if __name__ == '__main__':
    with TemporaryDirectory(prefix='patch-108-') as d:
        server = pgserver.get_server(d)
        conn = psycopg2.connect(server.get_uri())
        conn.autocommit = True
        try:
            with conn.cursor() as cursor:
                run(cursor)
        finally:
            conn.close()
            server.cleanup()
    print('patch_109 contract passed.')

"""Run the settings contract against disposable PostgreSQL, not production.
Requires pgserver and psycopg2-binary (development only).
"""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import pgserver
import psycopg2

ROOT = Path(__file__).resolve().parents[1] / 'supabase'
A = '11111111-1111-1111-1111-111111111111'
B = '22222222-2222-2222-2222-222222222222'
C = '33333333-3333-3333-3333-333333333333'
CHAT = '44444444-4444-4444-4444-444444444444'

STUB = '''
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema auth;
create schema private;
create schema realtime;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$
 select (nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'sub')::uuid
$$;
create function public.is_allowed(p_user uuid) returns boolean language sql stable as $$
  select p_user is not null and p_user <> '55555555-5555-5555-5555-555555555555'::uuid
$$;
create table public.profiles(id uuid primary key references auth.users on delete cascade,
 username text, display_name text, avatar_url text, last_seen_at timestamptz default now(),
 created_at timestamptz default now(), onboarded boolean not null default true);
create table public.blocked_users(blocker_id uuid, blocked_id uuid, primary key(blocker_id,blocked_id));
create table public.chats(id uuid primary key, type text, title text, photo_url text, direct_key text,
 seq bigint, last_message_text text, last_message_at timestamptz, last_sender_id uuid);
create table public.chat_members(chat_id uuid references public.chats on delete cascade,
 user_id uuid references auth.users on delete cascade, role text not null default 'member',
 last_read_seq bigint not null default 0, cleared_seq bigint,
 primary key(chat_id,user_id));
create function public.is_chat_member(p_chat uuid) returns boolean language sql stable as $$
 select exists (select 1 from public.chat_members where chat_id = p_chat and user_id = auth.uid())
$$;
create table public.rt_log(payload jsonb, event text, topic text);
create function realtime.send(payload jsonb,event text,topic text,private boolean default false)
returns void language sql as $$ insert into public.rt_log values (payload,event,topic) $$;
grant usage on schema public, auth to authenticated, anon;
grant select on public.profiles,public.chat_members,public.chats to authenticated;
grant update(last_read_seq) on public.chat_members to authenticated;
alter table public.profiles enable row level security;
create policy profile_read on public.profiles for select to authenticated using (public.is_allowed(auth.uid()));
create policy profile_update on public.profiles for update to authenticated using (id = auth.uid());
create view public.profiles_public as select id,username,display_name,avatar_url,last_seen_at from public.profiles;
create view public.chat_list as
select c.*,m.role my_role,'[]'::json members,m.last_read_seq my_last_read_seq,
  c.seq - m.last_read_seq unread_count, null::bigint group_min_read_seq
from public.chats c join public.chat_members m on c.id=m.chat_id;
grant select on public.chat_list to authenticated;
'''


def run(cursor):
    def value(sql, *args):
        cursor.execute(sql, args)
        return cursor.fetchone()[0]

    def role(uid=None):
        cursor.execute('reset role')
        value("select set_config('request.jwt.claims', %s, false)", json.dumps({'sub': uid} if uid else {}))
        if uid:
            cursor.execute('set role authenticated')

    def denies(sql):
        try:
            cursor.execute(sql)
        except psycopg2.errors.InsufficientPrivilege:
            return True
        return False

    cursor.execute(STUB)
    for patch in sorted(ROOT.glob('patch_06[0-3]_*.sql')):
        cursor.execute(patch.read_text())
    cursor.executemany('insert into auth.users(id) values (%s)', [(A,), (B,), (C,)])
    cursor.executemany('insert into public.profiles(id, username, display_name, avatar_url, about) values (%s,%s,%s,%s,%s)', [
        (A,'alice','Alice','alice-avatar','bio'), (B,'bob','Bob',None,None), (C,'cara','Cara',None,None)])
    cursor.execute("insert into public.chats(id,type,seq,last_message_text) values (%s,'direct',25,'preview')", (CHAT,))
    cursor.executemany('insert into public.chat_members(chat_id,user_id) values (%s,%s)', [(CHAT,A),(CHAT,B)])

    role(A)
    assert value('select count(*) from public.privacy_settings') == 1
    cursor.execute("update public.privacy_settings set last_seen='contacts', about='contacts', profile_photo='contacts', status='contacts', read_receipts=false")
    assert value('select about from public.readable_profile_card(%s)', A) == 'bio'
    assert value('select public.mark_read(%s, 10)', CHAT) == 10
    assert value('select unread_count from public.chat_list') == 15
    role(B)
    assert value('select last_seen_at is null and about is null from public.readable_profile_card(%s)', A)
    assert value('select last_seen_at is null and avatar_url is null from public.profiles_public where id=%s', A)
    assert not value('select public.can_see_status(%s)', A)
    assert denies('select about from public.profiles')
    assert denies('select last_read_seq from public.chat_members')
    assert denies('update public.chat_members set last_read_seq=99')
    assert value('select public.settings_visible_receipt(%s,%s)', CHAT, A) is None
    assert value('select group_min_read_seq from public.chat_list') == 0
    cursor.execute("select public.add_privacy_contact('alice')")
    assert value('select about from public.readable_profile_card(%s)', A) is None
    role(None)
    assert value('select count(*) from public.rt_log') == 0
    assert value('select last_read_seq from public.chat_members where user_id=%s', A) == 0
    role(A)
    cursor.execute("select public.add_privacy_contact('bob')")
    assert value('select count(*) from public.list_privacy_contacts()') == 1
    cursor.execute('update public.privacy_settings set read_receipts=true')
    assert value('select public.mark_read(%s, 10)', CHAT) == 10
    role(None)
    assert value('select count(*) from public.rt_log') == 0
    role(A)
    assert value('select public.mark_read(%s, 11)', CHAT) == 11
    role(B)
    assert value('select public.can_see_status(%s)', A)
    assert value('select last_seen_at is not null and avatar_url = %s from public.profiles_public where id=%s', 'alice-avatar', A)
    assert value('select about from public.readable_profile_card(%s)', A) == 'bio'
    assert value('select public.settings_visible_receipt(%s,%s)', CHAT, A) == 11
    role(C)
    assert value('select about from public.readable_profile_card(%s)', A) is None
    assert value('select public.settings_visible_receipt(%s,%s)', CHAT, A) is None
    role(None)
    cursor.execute('insert into public.blocked_users values (%s,%s)', (A,B))
    assert value('select count(*) from public.rt_log') == 3
    role(B)
    assert not value('select public.can_see_status(%s)', A)
    assert value('select last_seen_at is null and about is null from public.readable_profile_card(%s)', A)
    role(A)
    cursor.execute('delete from public.privacy_contacts where contact_id = %s', (B,))
    assert value('select count(*) from public.list_privacy_contacts()') == 0
    role(B)
    assert value('select count(*) from public.list_privacy_contacts()') == 1

if __name__ == '__main__':
    with TemporaryDirectory(prefix='privacy-contract-') as d:
        server = pgserver.get_server(d)
        conn = psycopg2.connect(server.get_uri())
        conn.autocommit = True
        with conn.cursor() as cursor:
            run(cursor)
        conn.close()
        server.cleanup()
    print('Settings PostgreSQL contract passed.')

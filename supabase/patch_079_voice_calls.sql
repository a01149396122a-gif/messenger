-- ============================================================
--  patch_037_voice_calls.sql
--
--  مكالمات صوتية فردية (1:1) جوه المحادثة.
--
--  الفكرة: نفس مسار الإشارات اللي شغال عندنا بالفعل. البث من العميل على
--  القنوات الخاصة محجوب (سياسة realtime.messages سامحة بـ"typing" بس —
--  patch_007)، فالإشارات كلها بتتكتب في جداول، وتريجر على السيرفر هو اللي
--  يبعت إشعار صغير على قناة المحادثة 'chat:<id>' (نفس نمط patch_018
--  و patch_032 و patch_034).
--
--  الإشعار اللي بيت Broadcast مفيهوش SDP ولا ICE ولا أي محتوى: رقم المكالمة
--  ورقم الإشارة ونوعها بس. العميل يقرأ الصف من الجدول و RLS بتتحقق على كل
--  قراءة، فالصلاحيات ما بتتلفّش حولها حاجة.
--
--  آمن يتشغّل أكتر من مرة (if not exists / create or replace / drop policy
--  before create).
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 1) جدول المكالمات: صف واحد لكل مكالمة من لحظة الرنين لآخر حالة.
-- ------------------------------------------------------------
create table if not exists public.call_sessions (
  id          uuid primary key default gen_random_uuid(),
  chat_id     uuid not null references public.chats(id) on delete cascade,
  caller_id   uuid not null references auth.users(id) on delete cascade,
  callee_id   uuid not null references auth.users(id) on delete cascade,
  kind        text not null default 'audio'
                check (kind in ('audio')),
  status      text not null default 'ringing'
                check (status in ('ringing','accepted','declined','ended','missed','failed')),
  started_at  timestamptz not null default now(),
  -- آخر لحظة مسموح فيها للمكالمة دي إنها ترن. أي عرض متأخر بعدها يتشال.
  expires_at  timestamptz not null default (now() + interval '45 seconds'),
  -- إحصاءات الاتصال بعد ما يخلص (بتتكتب مرة واحدة من أي طرف).
  used_relay       boolean,
  transport        text,
  audio_bytes      bigint,
  duration_seconds integer,
  answered_at timestamptz,
  ended_at    timestamptz,
  ended_by    uuid references auth.users(id) on delete set null,
  end_reason  text,
  constraint call_sessions_distinct_parties check (caller_id <> callee_id)
);

create index if not exists call_sessions_chat_started_idx
  on public.call_sessions (chat_id, started_at desc);

create index if not exists call_sessions_callee_status_idx
  on public.call_sessions (callee_id, status, started_at desc);

-- ملاحظة مقصودة: مفيش فهرس فريد بيمنع مكالمتين شغالين في نفس المحادثة.
-- السبب إن صف "ringing" ممكن يعلق لو التطبيق اتقفل فجأة، والفهرس الفريد
-- كان هيقفل المحادثة كلها لحد ما حد ينضّفه. العميل بيقفل أي مكالمة قديمة
-- عالقة قبل ما يبدأ مكالمة جديدة، والمستقبل بيتجاهل رنين أقدم من 60 ثانية.
-- ------------------------------------------------------------
-- 2) جدول الإشارات: offer / answer / ice / bye.
--    payload = JSON صغير (SDP أو مرشح ICE)، ومفيش نص رسايل هنا خالص.
-- ------------------------------------------------------------
create table if not exists public.call_signals (
  id         bigint generated always as identity primary key,
  call_id    uuid not null references public.call_sessions(id) on delete cascade,
  from_user  uuid not null references auth.users(id) on delete cascade,
  kind       text not null check (kind in ('offer','answer','ice','bye')),
  payload    jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  -- سقف على الحجم: SDP كبير شوية بس مش بالمئات كيلو
  constraint call_signals_payload_size check (pg_column_size(payload) < 32000)
);

create index if not exists call_signals_call_idx
  on public.call_signals (call_id, id);

-- ------------------------------------------------------------
-- 3) دالة مساعدة: أنا طرف في المكالمة دي؟
-- ------------------------------------------------------------
create or replace function public.is_call_participant(p_call uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from public.call_sessions c
     where c.id = p_call
       and (c.caller_id = (select auth.uid()) or c.callee_id = (select auth.uid()))
  );
$$;

revoke execute on function public.is_call_participant(uuid) from public, anon;
grant execute on function public.is_call_participant(uuid) to authenticated;

-- ------------------------------------------------------------
-- 4) RLS
-- ------------------------------------------------------------
alter table public.call_sessions enable row level security;
alter table public.call_signals  enable row level security;

-- قراءة: طرفي المكالمة بس (وعضو في المحادثة).
drop policy if exists call_sessions_select on public.call_sessions;
create policy call_sessions_select
  on public.call_sessions for select
  to authenticated
  using (
    public.is_chat_member(chat_id)
    and (caller_id = (select auth.uid()) or callee_id = (select auth.uid()))
  );

-- إنشاء: المتصل نفسه، وهو عضو في المحادثة، والمتصل بيه عضو فيها كمان.
drop policy if exists call_sessions_insert on public.call_sessions;
create policy call_sessions_insert
  on public.call_sessions for insert
  to authenticated
  with check (
    caller_id = (select auth.uid())
    and public.is_chat_member(chat_id)
    and exists (
      select 1 from public.chat_members m
       where m.chat_id = call_sessions.chat_id
         and m.user_id = call_sessions.callee_id
    )
  );

-- تحديث الحالة: الطرفين بس. تعديل الأطراف/المحادثة محجوب بتريجر تحت.
drop policy if exists call_sessions_update on public.call_sessions;
create policy call_sessions_update
  on public.call_sessions for update
  to authenticated
  using (caller_id = (select auth.uid()) or callee_id = (select auth.uid()))
  with check (caller_id = (select auth.uid()) or callee_id = (select auth.uid()));

-- مفيش حذف من التطبيق: السجل بيفضل (وممكن يتنضف لاحقًا من السيرفر).

drop policy if exists call_signals_select on public.call_signals;
create policy call_signals_select
  on public.call_signals for select
  to authenticated
  using (public.is_call_participant(call_id));

drop policy if exists call_signals_insert on public.call_signals;
create policy call_signals_insert
  on public.call_signals for insert
  to authenticated
  with check (
    from_user = (select auth.uid())
    and public.is_call_participant(call_id)
    and exists (
      select 1 from public.call_sessions c
       where c.id = call_signals.call_id
         and c.status in ('ringing','accepted')
    )
  );

-- ------------------------------------------------------------
-- 5) تريجر: منع العبث بأطراف المكالمة بعد إنشائها.
--    (RLS بتسمح للطرفين يعملوا update للحالة، مش لتغيير مين بيكلم مين)
-- ------------------------------------------------------------
create or replace function public.tg_call_session_guard()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.chat_id   <> old.chat_id
     or new.caller_id <> old.caller_id
     or new.callee_id <> old.callee_id
     or new.kind      <> old.kind then
    raise exception 'call_session_parties_immutable' using errcode = '42501';
  end if;

  -- الحالة بتمشي لقدام بس: مفيش رجوع من "ended" لـ"ringing".
  if old.status in ('ended','declined','missed','failed') and new.status <> old.status then
    raise exception 'call_session_already_closed' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke execute on function public.tg_call_session_guard() from public, anon, authenticated;

drop trigger if exists call_sessions_guard on public.call_sessions;
create trigger call_sessions_guard
  before update on public.call_sessions
  for each row execute function public.tg_call_session_guard();

-- ------------------------------------------------------------
-- 6) البث على قناة المحادثة
--    - call_changed  : مكالمة اتولدت أو حالتها اتغيرت
--    - call_signal   : إشارة WebRTC جديدة (رقمها ونوعها بس)
--    أي فشل في realtime.send بيتجاهل: البث تحسين، مش شرط لنجاح الكتابة.
-- ------------------------------------------------------------
create or replace function public.tg_broadcast_call_session()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_payload jsonb;
  v_user    uuid;
begin
  v_payload := jsonb_build_object(
    'call_id',   new.id,
    'chat_id',   new.chat_id,
    'status',    new.status,
    'caller_id', new.caller_id,
    'callee_id', new.callee_id,
    'event',     tg_op
  );

  begin
    perform realtime.send(v_payload, 'call_changed', 'chat:' || new.chat_id::text, true);
  exception when others then null;
  end;

  -- وقناة كل طرف كمان (نمط patch_032): عشان أي جهاز مفتوح يستقبل المكالمة
  -- الواردة حتى لو مش فاتح شاشة المحادثة دي.
  foreach v_user in array array[new.caller_id, new.callee_id]
  loop
    begin
      perform realtime.send(v_payload, 'call_changed', 'user:' || v_user::text, true);
    exception when others then null;
    end;
  end loop;

  return null;
end;
$$;

revoke execute on function public.tg_broadcast_call_session() from public, anon, authenticated;

drop trigger if exists call_sessions_broadcast on public.call_sessions;
create trigger call_sessions_broadcast
  after insert or update of status on public.call_sessions
  for each row execute function public.tg_broadcast_call_session();

create or replace function public.tg_broadcast_call_signal()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_chat uuid;
begin
  select c.chat_id into v_chat from public.call_sessions c where c.id = new.call_id;
  if v_chat is null then
    return null;
  end if;
  begin
    perform realtime.send(
      jsonb_build_object(
        'call_id',   new.call_id,
        'signal_id', new.id,
        'kind',      new.kind,
        'from_user', new.from_user
      ),
      'call_signal',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke execute on function public.tg_broadcast_call_signal() from public, anon, authenticated;

drop trigger if exists call_signals_broadcast on public.call_signals;
create trigger call_signals_broadcast
  after insert on public.call_signals
  for each row execute function public.tg_broadcast_call_signal();

-- ------------------------------------------------------------
-- 7) إشعار المكالمة الواردة لما التطبيق مقفول.
--    نفس مسار البوش الموجود (private.push_config + pg_net)، بس التريجر
--    بيبعت call_id بدل message_id، والريليه هو اللي يبني إشعار المكالمة.
--    لو الإعدادات لسه placeholders، التريجر بيسكت ويمشي.
-- ------------------------------------------------------------
create or replace function public.tg_push_on_call()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  cfg private.push_config;
begin
  if new.status <> 'ringing' then
    return new;
  end if;

  -- لو مسار البوش لسه ما اتظبطش خالص، بنسكت ونكمّل: الإشعار تحسين،
  -- وإنشاء المكالمة مش مربوط بيه.
  if to_regclass('private.push_config') is null then
    return new;
  end if;

  begin
    select * into cfg from private.push_config where id;
    if cfg.url is null
       or cfg.url = ''
       or position('PUT_PROJECT_REF' in cfg.url) > 0
       or cfg.secret is null
       or char_length(cfg.secret) < 24
       or position('PUT_' in cfg.secret) = 1 then
      return new;
    end if;

    perform net.http_post(
      url := cfg.url,
      headers := jsonb_strip_nulls(jsonb_build_object(
        'Content-Type', 'application/json',
        'x-webhook-secret', cfg.secret,
        'apikey', cfg.apikey,
        'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end
      )),
      body := jsonb_build_object(
        'type', 'INSERT',
        'table', 'call_sessions',
        'call_id', new.id
      ),
      timeout_milliseconds := 10000
    );
  exception when others then
    raise warning 'push trigger failed for call %: %', new.id, sqlerrm;
  end;

  return new;
end;
$$;

revoke execute on function public.tg_push_on_call() from public, anon, authenticated;

drop trigger if exists call_sessions_push_webhook on public.call_sessions;
create trigger call_sessions_push_webhook
  after insert on public.call_sessions
  for each row execute function public.tg_push_on_call();

-- ------------------------------------------------------------
-- 8) أثر المكالمة جوه المحادثة (رسالة نظام).
--
--    RLS بتمنع العميل يكتب type='system' (messages_insert_writer)، فالكتابة
--    هنا من السيرفر بس: تريجر على تغيّر حالة المكالمة.
--    العقد مع شاشة المحادثة: صف في messages بـ type='system' و sender_id =
--    المتصل، ونص جاهز للعرض زي أي رسالة. seq بيتحسب بالتريجر الموجود.
-- ------------------------------------------------------------
create or replace function public.tg_call_log_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_text text;
  v_secs int;
begin
  -- بنسجّل بس لو الحالة اتغيّرت فعلًا
  if new.status = old.status then
    return new;
  end if;

  if new.status = 'missed' then
    v_text := '📞 مكالمة صوتية فائتة';
  elsif new.status = 'declined' then
    v_text := '📞 مكالمة صوتية مرفوضة';
  elsif new.status = 'failed' then
    v_text := '📞 مكالمة صوتية ما اتوصلتش';
  elsif new.status = 'ended' and old.status = 'accepted' then
    v_secs := greatest(0, coalesce(
      extract(epoch from (coalesce(new.ended_at, now()) - coalesce(new.answered_at, new.started_at)))::int,
      0
    ));
    v_text := '📞 مكالمة صوتية · ' || lpad((v_secs / 60)::text, 2, '0')
              || ':' || lpad((v_secs % 60)::text, 2, '0');
  else
    -- ringing/acccepted/... مفيش رسالة
    return new;
  end if;

  -- لو المحادثة اتشالت أو المتصل مش عضو خلاص، منكتبش حاجة
  if not exists (
    select 1 from public.chat_members m
     where m.chat_id = new.chat_id and m.user_id = new.caller_id
  ) then
    return new;
  end if;

  begin
    insert into public.messages (chat_id, sender_id, seq, content, type)
    values (new.chat_id, new.caller_id, 0, v_text, 'system');
  exception when others then
    -- الرسالة تحسين مش شرط لنجاح تغيير حالة المكالمة
    raise warning 'call log message failed for call %: %', new.id, sqlerrm;
  end;

  return new;
end;
$$;

revoke execute on function public.tg_call_log_message() from public, anon, authenticated;

drop trigger if exists call_sessions_log_message on public.call_sessions;
create trigger call_sessions_log_message
  after update of status on public.call_sessions
  for each row execute function public.tg_call_log_message();

commit;

-- ------------------------------------------------------------
-- للتحقق بعد التشغيل:
--   select count(*) from pg_tables where tablename in ('call_sessions','call_signals');      -- 2
--   select count(*) from pg_trigger where tgname in ('call_sessions_broadcast','call_signals_broadcast','call_sessions_push_webhook','call_sessions_guard');  -- 4
--   select relrowsecurity from pg_class where relname = 'call_sessions';                      -- true
-- ------------------------------------------------------------

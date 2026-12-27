-- ============================================================
--  patch_172 — استطلاع الرأي (polls)
-- ============================================================
-- NOT APPLIED — الملف بس، للمراجعة والتطبيق من وكيل Supabase.
--
-- الشكل:
--   * `polls`: صف لكل استطلاع، مربوط برسالة واحدة في المحادثة
--     (`message_id` فريد). السؤال بيتخزن كمان في `messages.content` عشان
--     معاينة القايمة والإشعار والبحث يشتغلوا من غير أي قراءة زيادة.
--   * `poll_options`: من ٢ لـ١٢ خيار، بترتيب (`position` من ٠).
--   * `poll_votes`: مفتاح أساسي (option_id, voter_id) — يعني صوت واحد لكل
--     خيار لكل مصوّت، وإعادة التصويت بتحدّث مش بتكرّر.
--   * `messages.type` بقى فيه 'poll' (القيد اتوسّع، ومفيش نوع قديم اتشال).
--
-- الدوال:
--   * `create_poll(...)` — بتعمل الرسالة والاستطلاع والخيارات في معاملة
--     واحدة. مفيش حالة وسطى (رسالة استطلاع من غير خيارات). بترجّع
--     `{message, poll}`.
--   * `poll_results(chat, message_ids[])` — نتيجة استطلاعات المحادثة في
--     نداء واحد: عدد الأصوات لكل خيار، إجمالي المصوّتين، وأصواتي أنا.
--     أسماء المصوّتين بترجع فاضية لو `hide_voters` = true (السر ده بيتفرض
--     هنا على السيرفر، مش في الواجهة).
--   * `poll_vote(poll, option_ids[])` — تصويت آمن: بيتحقق من العضوية، ومن
--     إن الخيارات بتاعة الاستطلاع ده، ومن قاعدة «خيار واحد» لو مش متعدد،
--     ومن وقت الإغلاق. بيستبدل الأصوات القديمة بالجديدة (تصويت/إلغاء
--     تصويت/تبديل) في معاملة واحدة، وبيرجّع النتيجة الجديدة.
--
-- الـRLS: القراءة المباشرة لعضو المحادثة بس، و`poll_votes` قراءته لصاحب
-- الصوت نفسه فقط. مفيش سياسة كتابة على التلات جداول — كل الكتابة من
-- الدوال (security definer)، فالكلاينت ما يقدرش يزوّر صوت حد تاني ولا
-- يزوّد خيار بعد الإنشاء.
--
-- المزامنة: تريجر على `poll_votes` بيبعت `poll_changed` على قناة
-- `chat:<id>` (نفس نمط patch_034 للتفاعلات) — الإشارة فيها poll_id و
-- message_id بس، والكلاينت بيعيد القراءة من `poll_results` (RLS بتتحقق على
-- كل قراءة).
--
-- التراجع: patch_172_polls_ROLLBACK.sql
--
-- آمن يتشغّل أكتر من مرة: `if not exists` + `create or replace` + قيد
-- النوع بيتشال ويتضاف من جديد.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- ١) نوع الرسالة
-- ------------------------------------------------------------
alter table public.messages drop constraint if exists messages_type_check;
alter table public.messages add constraint messages_type_check
  check (type = any (array[
    'text'::text, 'image'::text, 'file'::text, 'voice'::text,
    'sticker'::text, 'system'::text, 'poll'::text
  ]));

-- ------------------------------------------------------------
-- ٢) الجداول
-- ------------------------------------------------------------
create table if not exists public.polls (
  id             uuid primary key default gen_random_uuid(),
  message_id     uuid not null unique references public.messages (id) on delete cascade,
  chat_id        uuid not null references public.chats (id) on delete cascade,
  question       text not null,
  allow_multiple boolean not null default false,
  hide_voters    boolean not null default false,
  closes_at      timestamptz,
  created_by     uuid not null references auth.users (id) on delete cascade,
  created_at     timestamptz not null default now(),
  constraint polls_question_len check (char_length(btrim(question)) between 1 and 255)
);

comment on table public.polls is
  'استطلاع رأي واحد لكل رسالة. الخيارات في poll_options والأصوات في '
  'poll_votes. الإنشاء والتصويت من الدوال بس (create_poll / poll_vote).';

create index if not exists polls_chat_idx
  on public.polls (chat_id, created_at desc);

create table if not exists public.poll_options (
  id       uuid primary key default gen_random_uuid(),
  poll_id  uuid not null references public.polls (id) on delete cascade,
  position smallint not null,
  text     text not null,
  constraint poll_options_text_len check (char_length(btrim(text)) between 1 and 100),
  constraint poll_options_position_range check (position between 0 and 11),
  constraint poll_options_poll_position_unique unique (poll_id, position)
);

create index if not exists poll_options_poll_idx
  on public.poll_options (poll_id, position);

create table if not exists public.poll_votes (
  poll_id    uuid not null references public.polls (id) on delete cascade,
  option_id  uuid not null references public.poll_options (id) on delete cascade,
  voter_id   uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (option_id, voter_id)
);

create index if not exists poll_votes_poll_voter_idx
  on public.poll_votes (poll_id, voter_id);

-- ------------------------------------------------------------
-- ٣) الـRLS والصلاحيات
-- ------------------------------------------------------------
alter table public.polls        enable row level security;
alter table public.poll_options enable row level security;
alter table public.poll_votes   enable row level security;

revoke all on public.polls        from anon, authenticated;
revoke all on public.poll_options from anon, authenticated;
revoke all on public.poll_votes   from anon, authenticated;

grant select on public.polls        to authenticated;
grant select on public.poll_options to authenticated;
grant select on public.poll_votes   to authenticated;

drop policy if exists polls_select_member on public.polls;
create policy polls_select_member on public.polls
  for select to authenticated
  using (public.is_chat_member(chat_id));

drop policy if exists poll_options_select_member on public.poll_options;
create policy poll_options_select_member on public.poll_options
  for select to authenticated
  using (exists (
    select 1 from public.polls p
     where p.id = poll_options.poll_id
       and public.is_chat_member(p.chat_id)
  ));

-- الأصوات: صاحب الصوت بس. الباقي بيقرا الأعداد من poll_results،
-- فإخفاء أسماء المصوّتين مضمون على مستوى القاعدة مش الواجهة.
drop policy if exists poll_votes_select_own on public.poll_votes;
create policy poll_votes_select_own on public.poll_votes
  for select to authenticated
  using (voter_id = (select auth.uid()));

-- ------------------------------------------------------------
-- ٤) شكل الاستطلاع في JSON (يستخدمه كل الدوال تحت)
-- ------------------------------------------------------------
create or replace function public._poll_json(p_poll uuid, p_me uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with p as (
    select * from public.polls where id = p_poll
  ),
  opts as (
    select
      o.id,
      o.text,
      o.position,
      (select count(*)::int
         from public.poll_votes v
        where v.option_id = o.id) as votes,
      case
        when p.hide_voters then '[]'::jsonb
        else coalesce((
          select jsonb_agg(
                   jsonb_build_object(
                     'user_id', v.voter_id,
                     'name', coalesce(
                       nullif(btrim(coalesce(pr.display_name, '')), ''),
                       pr.username,
                       ''
                     )
                   )
                   order by v.created_at, v.voter_id
                 )
            from public.poll_votes v
            left join public.profiles pr on pr.id = v.voter_id
           where v.option_id = o.id
        ), '[]'::jsonb)
      end as voters
    from public.poll_options o
    join p on p.id = o.poll_id
  )
  select jsonb_build_object(
    'id', p.id,
    'message_id', p.message_id,
    'chat_id', p.chat_id,
    'question', p.question,
    'allow_multiple', p.allow_multiple,
    'hide_voters', p.hide_voters,
    'closes_at', p.closes_at,
    'created_by', p.created_by,
    'created_at', p.created_at,
    'closed', (p.closes_at is not null and p.closes_at <= now()),
    'total_voters', (
      select count(distinct v.voter_id)::int
        from public.poll_votes v
       where v.poll_id = p.id
    ),
    'my_option_ids', coalesce((
      select jsonb_agg(v.option_id)
        from public.poll_votes v
       where v.poll_id = p.id
         and v.voter_id = p_me
    ), '[]'::jsonb),
    'options', coalesce((
      select jsonb_agg(
               jsonb_build_object(
                 'id', opts.id,
                 'text', opts.text,
                 'position', opts.position,
                 'votes', opts.votes,
                 'voters', opts.voters
               )
               order by opts.position
             )
        from opts
    ), '[]'::jsonb)
  )
  from p;
$$;

revoke all on function public._poll_json(uuid, uuid) from public, anon, authenticated;

-- ------------------------------------------------------------
-- ٥) إنشاء استطلاع
-- ------------------------------------------------------------
-- بيعمل الرسالة والاستطلاع والخيارات في معاملة واحدة. أي خطأ = مفيش أي
-- صف اتكتب (مفيش رسالة استطلاع من غير خيارات).
--
-- بيرمي استثناء لو: مش مسجّل دخول / الحساب مش مسموح / الإيميل مش متأكد /
-- مش عضو في المحادثة / مش مسموح له يكتب فيها (قارئ أو «المشرفين بس») /
-- السؤال أو الخيارات مش مطابقة للحدود / وقت الانتهاء في الماضي / عدّى حد
-- المحاولات.
create or replace function public.create_poll(
  p_chat           uuid,
  p_question       text,
  p_options        text[],
  p_allow_multiple boolean     default false,
  p_hide_voters    boolean     default false,
  p_closes_at      timestamptz default null,
  p_reply_to       uuid        default null,
  p_client_msg_id  text        default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me       uuid := (select auth.uid());
  v_question text := btrim(coalesce(p_question, ''));
  v_opts     text[] := '{}'::text[];
  v_raw      text;
  v_clean    text;
  v_i        int;
  v_poll     uuid := gen_random_uuid();
  v_msg      public.messages%rowtype;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required' using errcode = '28000';
  end if;
  if not public.is_verified() then
    raise exception 'email not verified' using errcode = '28000';
  end if;
  if p_chat is null then
    raise exception 'chat required' using errcode = '22023';
  end if;
  if not public.is_chat_member(p_chat) then
    raise exception 'not a member' using errcode = '42501';
  end if;
  if not public.chat_can_write(p_chat) then
    raise exception 'not allowed to write' using errcode = '42501';
  end if;

  if char_length(v_question) < 1 then
    raise exception 'empty question' using errcode = '22023';
  end if;
  if char_length(v_question) > 255 then
    raise exception 'question too long' using errcode = '22023';
  end if;

  if p_options is null or array_length(p_options, 1) is null then
    raise exception 'options required' using errcode = '22023';
  end if;
  if array_length(p_options, 1) < 2 or array_length(p_options, 1) > 12 then
    raise exception 'options count' using errcode = '22023';
  end if;

  for v_i in 1 .. array_length(p_options, 1) loop
    v_raw := coalesce(p_options[v_i], '');
    v_clean := btrim(v_raw);
    if char_length(v_clean) < 1 then
      raise exception 'empty option' using errcode = '22023';
    end if;
    if char_length(v_clean) > 100 then
      raise exception 'option too long' using errcode = '22023';
    end if;
    if exists (
      select 1 from unnest(v_opts) as existing
       where lower(existing) = lower(v_clean)
    ) then
      raise exception 'duplicate option' using errcode = '22023';
    end if;
    v_opts := array_append(v_opts, v_clean);
  end loop;

  if p_closes_at is not null and p_closes_at <= now() then
    raise exception 'expiry must be in the future' using errcode = '22023';
  end if;

  if p_reply_to is not null and not exists (
    select 1 from public.messages m
     where m.id = p_reply_to
       and m.chat_id = p_chat
  ) then
    raise exception 'reply target is in another chat' using errcode = '22023';
  end if;

  -- الاستطلاعات مش رسايل كتير: ٢٠ في الساعة كفاية لأسوأ استخدام حقيقي.
  if not private.bump_rate('poll:' || v_me::text, 20, interval '1 hour') then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  insert into public.messages (
    chat_id, sender_id, content, type, reply_to, client_msg_id, metadata
  )
  values (
    p_chat, v_me, v_question, 'poll', p_reply_to, p_client_msg_id,
    jsonb_build_object('poll_id', v_poll::text)
  )
  returning * into v_msg;

  insert into public.polls (
    id, message_id, chat_id, question,
    allow_multiple, hide_voters, closes_at, created_by
  )
  values (
    v_poll, v_msg.id, p_chat, v_question,
    coalesce(p_allow_multiple, false), coalesce(p_hide_voters, false),
    p_closes_at, v_me
  );

  for v_i in 1 .. array_length(v_opts, 1) loop
    insert into public.poll_options (poll_id, position, text)
    values (v_poll, (v_i - 1)::smallint, v_opts[v_i]);
  end loop;

  return jsonb_build_object(
    'message', to_jsonb(v_msg),
    'poll', public._poll_json(v_poll, v_me)
  );
end;
$$;

revoke all on function public.create_poll(
  uuid, text, text[], boolean, boolean, timestamptz, uuid, text
) from public, anon;
grant execute on function public.create_poll(
  uuid, text, text[], boolean, boolean, timestamptz, uuid, text
) to authenticated;

-- ------------------------------------------------------------
-- ٦) قراءة نتائج استطلاعات محادثة
-- ------------------------------------------------------------
-- `p_message_ids` = رسايل الصفحة المعروضة (بحد أقصى ١٠٠). null = كل
-- استطلاعات المحادثة.
create or replace function public.poll_results(
  p_chat        uuid,
  p_message_ids uuid[] default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_me  uuid := (select auth.uid());
  v_ids uuid[];
  v_out jsonb;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if p_chat is null or not public.is_chat_member(p_chat) then
    raise exception 'not a member' using errcode = '42501';
  end if;

  v_ids := p_message_ids;
  if v_ids is not null and array_length(v_ids, 1) > 100 then
    v_ids := v_ids[1:100];
  end if;

  select coalesce(
           jsonb_agg(public._poll_json(p.id, v_me) order by p.created_at),
           '[]'::jsonb
         )
    into v_out
    from public.polls p
   where p.chat_id = p_chat
     and (v_ids is null or p.message_id = any (v_ids));

  return v_out;
end;
$$;

revoke all on function public.poll_results(uuid, uuid[]) from public, anon;
grant execute on function public.poll_results(uuid, uuid[]) to authenticated;

-- ------------------------------------------------------------
-- ٧) التصويت
-- ------------------------------------------------------------
-- `p_option_ids` = اختياراتي النهائية بعد الضغطة (مش فرق). القاعدة:
--   * قائمة فاضية = إلغاء كل أصواتي.
--   * استطلاع بخيار واحد: أقصى خيار واحد.
--   * كل خيار لازم يكون تابع للاستطلاع ده (مش استطلاع تاني).
--   * الاستطلاع المقفول (closes_at عدّى) أو رسالته متحذوفة = مرفوض.
create or replace function public.poll_vote(
  p_poll       uuid,
  p_option_ids uuid[]
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me   uuid := (select auth.uid());
  v_poll public.polls%rowtype;
  v_ids  uuid[] := coalesce(p_option_ids, '{}'::uuid[]);
  v_bad  int := 0;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  if not public.is_allowed(v_me) then
    raise exception 'invite_required' using errcode = '28000';
  end if;
  if p_poll is null then
    raise exception 'poll required' using errcode = '22023';
  end if;

  select * into v_poll from public.polls where id = p_poll;
  if not found then
    raise exception 'poll not found' using errcode = 'P0002';
  end if;
  if not public.is_chat_member(v_poll.chat_id) then
    raise exception 'not a member' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.messages m
     where m.id = v_poll.message_id
       and m.deleted_at is not null
  ) then
    raise exception 'poll deleted' using errcode = '22023';
  end if;
  if v_poll.closes_at is not null and v_poll.closes_at <= now() then
    raise exception 'poll closed' using errcode = '22023';
  end if;

  -- نفس الخيار مرتين في نفس النداء = صوت واحد.
  v_ids := array(select distinct x from unnest(v_ids) as x where x is not null);

  if array_length(v_ids, 1) is not null then
    if not v_poll.allow_multiple and array_length(v_ids, 1) > 1 then
      raise exception 'single choice poll' using errcode = '22023';
    end if;

    select count(*) into v_bad
      from unnest(v_ids) as x
     where not exists (
       select 1 from public.poll_options o
        where o.id = x
          and o.poll_id = v_poll.id
     );
    if v_bad > 0 then
      raise exception 'option not in poll' using errcode = '22023';
    end if;
  end if;

  if not private.bump_rate(
    'pollvote:' || v_me::text, 120, interval '1 minute'
  ) then
    raise exception 'too many requests' using errcode = '53400';
  end if;

  delete from public.poll_votes v
   where v.poll_id = v_poll.id
     and v.voter_id = v_me
     and not (v.option_id = any (v_ids));

  insert into public.poll_votes (poll_id, option_id, voter_id)
  select v_poll.id, x, v_me
    from unnest(v_ids) as x
  on conflict (option_id, voter_id) do nothing;

  return public._poll_json(v_poll.id, v_me);
end;
$$;

revoke all on function public.poll_vote(uuid, uuid[]) from public, anon;
grant execute on function public.poll_vote(uuid, uuid[]) to authenticated;

-- ------------------------------------------------------------
-- ٨) إغلاق الاستطلاع (صاحبه بس)
-- ------------------------------------------------------------
-- نفس أثر «وقت الانتهاء» بس فوري: بيحط `closes_at = now()`، فكل قراءة
-- بعد كده بترجع `closed = true`، والتصويت بيرفض. بيتنادى من الشاشة لو
-- احتاجنا زرار «إنهاء الاستطلاع» (مرجع التصميم بيقفل بوقت بس، فالزرار
-- ده زيادة مش نقص).
--
-- بيرمي استثناء لو: مش مسجّل دخول / الاستطلاع مش موجود / مش أنا صاحبه /
-- الاستطلاع مقفول خلاص.
create or replace function public.close_poll(p_poll uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me   uuid := (select auth.uid());
  v_poll public.polls%rowtype;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;

  select * into v_poll from public.polls where id = p_poll;
  if not found then
    raise exception 'poll not found' using errcode = 'P0002';
  end if;
  if v_poll.created_by <> v_me then
    raise exception 'only the creator can close the poll' using errcode = '42501';
  end if;
  if v_poll.closes_at is not null and v_poll.closes_at <= now() then
    return public._poll_json(v_poll.id, v_me);
  end if;

  update public.polls
     set closes_at = now()
   where id = v_poll.id;

  return public._poll_json(v_poll.id, v_me);
end;
$$;

revoke all on function public.close_poll(uuid) from public, anon;
grant execute on function public.close_poll(uuid) to authenticated;

-- ------------------------------------------------------------
-- ٩) بث تغيير الأصوات على قناة المحادثة
-- ------------------------------------------------------------
-- نفس نمط patch_034: إشارة فيها poll_id و message_id بس. الكلاينت بيعيد
-- قراءة poll_results (RLS بتتحقق على كل قراءة)، فمفيش أسماء مصوّتين
-- بتتسرّب على قناة، ولا قناة زيادة لكل استطلاع.
create or replace function public.tg_broadcast_poll_vote()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_poll uuid := coalesce(new.poll_id, old.poll_id);
  v_chat uuid;
  v_msg  uuid;
begin
  select p.chat_id, p.message_id
    into v_chat, v_msg
    from public.polls p
   where p.id = v_poll;

  if v_chat is null then
    return null;
  end if;

  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id', v_chat,
        'poll_id', v_poll,
        'message_id', v_msg,
        'event', tg_op
      ),
      'poll_changed',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;
  return null;
end;
$$;

revoke all on function public.tg_broadcast_poll_vote() from public, anon, authenticated;

drop trigger if exists poll_votes_broadcast on public.poll_votes;
create trigger poll_votes_broadcast
  after insert or delete on public.poll_votes
  for each row
  execute function public.tg_broadcast_poll_vote();

commit;

-- ============================================================
-- التحقق بعد التطبيق (تلات مستخدمين: المالك، العضو، الغريب)
-- ============================================================
-- الحسابات: A = مالك/عضو المحادثة، B = عضو تاني، C = مش عضو.
-- نفّذ كل سطر وانت مسجّل بحساب صاحبه (anon key + JWT بتاعه).
--
-- ١) إنشاء:
--    select public.create_poll(
--      '<chat>', 'نتقابل امتى؟',
--      array['الجمعة', 'السبت'], false, false, null, null, 'c-1'
--    );
--    -- المتوقع: jsonb فيه message.type = 'poll' وpoll.options عددها ٢.
--    select public.create_poll('<chat>', 'س', array['أ'], false);
--    -- المتوقع: خطأ 22023 (خيارات أقل من ٢).
--    select public.create_poll('<chat>', 'س', array['أ','ب'], false, false, now() - interval '1 hour');
--    -- المتوقع: خطأ 22023 (وقت الانتهاء في الماضي).
--    select public.create_poll('<chat>', 'س', array['أ','أ']);
--    -- المتوقع: خطأ 22023 (خيار مكرر).
--
-- ٢) العضوية (C = غريب):
--    select public.poll_results('<chat>', null);      -- خطأ 42501
--    select public.poll_vote('<poll>', array['<opt1>']); -- خطأ 42501
--    select public.create_poll('<chat>', 'س', array['أ','ب']); -- خطأ 42501
--    select * from public.polls;                       -- صفر صفوف (RLS)
--
-- ٣) التصويت (B عضو):
--    select public.poll_vote('<poll>', array['<opt1>']);  -- total_voters = 1
--    select public.poll_vote('<poll>', array['<opt2>']);  -- تبديل: 1 مش 2
--    select public.poll_vote('<poll>', array['<opt1>','<opt2>']); -- خطأ 22023 (خيار واحد)
--    select public.poll_vote('<poll>', array[]::uuid[]);   -- إلغاء: total_voters = 0
--    select public.poll_vote('<poll>', array['<opt_of_other_poll>']); -- خطأ 22023
--    select * from public.poll_votes;   -- B يشوف صوته بس
--
-- ٤) الإخفاء:
--    -- استطلاع hide_voters = true، وصوّت B وبعده A:
--    select public.poll_results('<chat>', null);
--    -- المتوقع: options[].voters = [] للجميع، والأعداد صح.
--
-- ٥) الإغلاق:
--    update public.polls set closes_at = now() - interval '1 minute' where id = '<poll>';
--    select public.poll_vote('<poll>', array['<opt1>']); -- خطأ 22023 (poll closed)
--    select public.poll_results('<chat>', null); -- closed = true
--
-- ٦) الإغلاق اليدوي (صاحب الاستطلاع بس):
--    select public.close_poll('<poll>');            -- closed = true (A)
--    select public.close_poll('<poll>');            -- خطأ 42501 (B مش صاحبه)

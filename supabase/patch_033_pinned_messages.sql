-- patch_033_pinned_messages.sql
-- الرسايل المثبتة في المحادثة. NOT APPLIED — للمراجعة والتطبيق من Supabase agent.
--
-- الشكل: صف لكل (محادثة، رسالة). مش عمود على messages، لأن الرسالة الواحدة
-- ممكن تكون في محادثة واحدة بس — الصف هنا بيمثل "مثبتة في المحادثة دي".
-- الإلغاء = حذف الصف، فمفيش حالة "مثبتة ولا لأ" مكررة في مكانين.
--
-- الصلاحيات: أي عضو يقدر يشوف المثبت. التثبيت والإلغاء: في الفردية أي عضو،
-- وفي المجموعة أدمن أو مالك (زي واتساب). اللي ثبّت يقدر يشيل تثبيته هو كمان.

begin;

create table if not exists public.pinned_messages (
  chat_id uuid not null references public.chats (id) on delete cascade,
  message_id uuid not null references public.messages (id) on delete cascade,
  pinned_by uuid references auth.users (id) on delete set null,
  pinned_at timestamptz not null default now(),
  primary key (chat_id, message_id)
);

create index if not exists pinned_messages_chat_idx
  on public.pinned_messages (chat_id, pinned_at desc);

alter table public.pinned_messages enable row level security;

revoke all on public.pinned_messages from anon;
grant select, insert, delete on public.pinned_messages to authenticated;

-- 1) القراءة: أي عضو
drop policy if exists pinned_messages_read on public.pinned_messages;
create policy pinned_messages_read on public.pinned_messages
  for select to authenticated
  using (public.is_chat_member(chat_id));

-- 2) التثبيت: عضو، والرسالة من نفس المحادثة، وفي المجموعة أدمن/مالك
drop policy if exists pinned_messages_insert on public.pinned_messages;
create policy pinned_messages_insert on public.pinned_messages
  for insert to authenticated
  with check (
    pinned_by = (select auth.uid())
    and public.is_chat_member(chat_id)
    and exists (
      select 1 from public.messages m
       where m.id = message_id and m.chat_id = pinned_messages.chat_id
    )
    and (
      (select c.type from public.chats c where c.id = chat_id) = 'direct'
      or exists (
        select 1 from public.chat_members cm
         where cm.chat_id = pinned_messages.chat_id
           and cm.user_id = (select auth.uid())
           and cm.role in ('owner', 'admin')
      )
    )
  );

-- 3) الإلغاء: اللي ثبّت، أو أدمن/مالك
drop policy if exists pinned_messages_delete on public.pinned_messages;
create policy pinned_messages_delete on public.pinned_messages
  for delete to authenticated
  using (
    public.is_chat_member(chat_id)
    and (
      pinned_by = (select auth.uid())
      or exists (
        select 1 from public.chat_members cm
         where cm.chat_id = pinned_messages.chat_id
           and cm.user_id = (select auth.uid())
           and cm.role in ('owner', 'admin')
      )
    )
  );

-- 4) البث: تثبيت/إلغاء بيوصل لكل أعضاء المحادثة على قناتهم الشخصية،
--    وعلى قناة المحادثة كمان (زي الرسايل) لحد ما نبني على قناة المستخدم بس.
create or replace function public.tg_broadcast_pin()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_chat uuid := coalesce(new.chat_id, old.chat_id);
  v_message uuid := coalesce(new.message_id, old.message_id);
  v_member uuid;
begin
  begin
    perform realtime.send(
      jsonb_build_object('chat_id', v_chat, 'message_id', v_message, 'event', tg_op),
      'pinned_changed',
      'chat:' || v_chat::text,
      true
    );
  exception when others then null;
  end;

  for v_member in
    select cm.user_id from public.chat_members cm where cm.chat_id = v_chat
  loop
    begin
      perform realtime.send(
        jsonb_build_object('chat_id', v_chat, 'message_id', v_message, 'event', tg_op),
        'pinned_changed',
        'user:' || v_member::text,
        true
      );
    exception when others then null;
    end;
  end loop;

  return null;
end;
$$;

revoke execute on function public.tg_broadcast_pin() from public, anon, authenticated;

drop trigger if exists pinned_messages_broadcast on public.pinned_messages;
create trigger pinned_messages_broadcast
  after insert or delete on public.pinned_messages
  for each row execute function public.tg_broadcast_pin();

-- 5) قراءة المثبت في نداء واحد: الرسالة نفسها مع محتواها.
create or replace function public.my_pinned_messages(p_chat uuid)
returns table (
  message_id uuid,
  chat_id uuid,
  sender_id uuid,
  sender_name text,
  content text,
  type text,
  seq bigint,
  created_at timestamptz,
  pinned_at timestamptz
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select m.id,
         m.chat_id,
         m.sender_id,
         case when m.sender_id is null then 'حساب محذوف'
              else coalesce(p.display_name, p.username, '') end,
         m.content,
         m.type,
         m.seq,
         m.created_at,
         pm.pinned_at
    from public.pinned_messages pm
    join public.messages m on m.id = pm.message_id
    left join public.profiles p on p.id = m.sender_id
   where pm.chat_id = p_chat
     and public.is_chat_member(p_chat)
     and m.deleted_at is null
   order by pm.pinned_at desc
   limit 50;
$$;

revoke execute on function public.my_pinned_messages(uuid) from public, anon;
grant execute on function public.my_pinned_messages(uuid) to authenticated;

commit;

-- للتحقق بعد التطبيق:
--   select * from public.my_pinned_messages('<chat uuid>');
--   -- عضو عادي في جروب: insert لازم يترفض
--   -- غير عضو: select لازم يرجّع صفر

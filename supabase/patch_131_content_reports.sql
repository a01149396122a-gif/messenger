-- ============================================================
-- patch_131 — بند ٧: جدول بلاغات المحتوى (رسالة / شخص / مجموعة)
-- ============================================================
-- المشكلة: مفيش أي مكان في السيرفر يستقبل بلاغ عن رسالة أو حساب أو
-- مجموعة. الشات مافيهوش زرار «إبلاغ» أصلًا، فالمستخدم ماعندهوش طريقة
-- يبلّغ عن حد إلا من برّه التطبيق.
--
-- الحل: جدول `content_reports` إدخال بس للمستخدم، والقراءة والمراجعة
-- بـservice_role. السياسة بتتأكد من تلات حاجات:
--   ١. المُبلّغ هو صاحب الصف (مفيش بلاغ باسم حد تاني).
--   ٢. المُبلّغ عضو في المحادثة اللي البلاغ اتاخد منها.
--   ٣. النوع واحد من التلاتة المعروفين، والسبب مش فاضي.
-- التكرار: مفيش بلاغين لنفس الهدف من نفس الشخص (unique).
-- ============================================================

begin;

create table if not exists public.content_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users (id) on delete cascade,
  target_kind text not null check (target_kind in ('message', 'user', 'chat')),
  target_id   uuid not null,
  chat_id     uuid not null references public.chats (id) on delete cascade,
  reason      text not null,
  created_at  timestamptz not null default now(),
  constraint content_report_reason_len check (char_length(reason) between 1 and 120),
  constraint content_report_no_self check (target_kind <> 'user' or target_id <> reporter_id),
  unique (reporter_id, target_kind, target_id)
);

create index if not exists content_reports_target_idx
  on public.content_reports (target_kind, target_id);
create index if not exists content_reports_created_idx
  on public.content_reports (created_at desc);

alter table public.content_reports enable row level security;

-- المستخدم بيكتب بلاغه بس. القراءة للمراجعة من لوحة السوبابيز.
revoke all on public.content_reports from anon, authenticated;
grant insert on public.content_reports to authenticated;

drop policy if exists content_reports_insert_member on public.content_reports;
create policy content_reports_insert_member on public.content_reports
  for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and exists (
      select 1
        from public.chat_members m
       where m.chat_id = content_reports.chat_id
         and m.user_id = (select auth.uid())
    )
    -- البلاغ عن رسالة لازم تكون الرسالة في نفس المحادثة اللي بعتنا منها.
    and (
      content_reports.target_kind <> 'message'
      or exists (
        select 1
          from public.messages msg
         where msg.id = content_reports.target_id
           and msg.chat_id = content_reports.chat_id
      )
    )
    -- البلاغ عن مجموعة لازم تكون هي نفس المحادثة.
    and (
      content_reports.target_kind <> 'chat'
      or content_reports.target_id = content_reports.chat_id
    )
  );

commit;

-- التحقق بعد التطبيق:
--   select count(*) from public.content_reports;   -- 0
--   -- بلاغ من عضو في محادثة على رسالة فيها:
--   -- insert into public.content_reports (reporter_id, target_kind, target_id, chat_id, reason)
--   --   values (auth.uid(), 'message', '<message_id>', '<chat_id>', 'محتوى مسيء أو كراهية');

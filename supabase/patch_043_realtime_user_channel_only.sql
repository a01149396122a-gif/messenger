-- patch_043_realtime_user_channel_only.sql
-- إصلاح ثغرة: أي مستخدم مسجل كان يقدر يشترك في قناة أي محادثة.
--
-- الخلفية: patch_032 عمل سياسة user_channel_read على realtime.messages بالشكل
--   realtime.topic() = 'user:' || auth.uid()  OR  realtime.topic() like 'chat:%'
-- وفرع 'chat:%' ده بيلغي سياسة patch_002 (chat_members_can_receive اللي بتشترط
-- is_chat_member) لأن سياسات RLS بتتجمع بـ OR.
--
-- اللي بيتغيّر:
--   السياسة بقت على القناة الشخصية بس: extension = 'broadcast' و
--   realtime.topic() = 'user:' || auth.uid().
--
-- اللي ممكن يتأثر:
--   - الكلاينت الحالي بيشترك في 'user:<uid>' → مفيش أي تغيير.
--   - أي نسخة قديمة لسه بتشترك في 'chat:<id>' هتفضل شغالة للأعضاء بس، من
--     سياسة patch_002 (لو اتمسحت في يوم من الأيام، النسخ القديمة هتسكت).
--   - غير الأعضاء بيفقدوا القدرة على متابعة قناة محادثة مش بتاعتهم (المقصود).
--
-- التحقق بعد التطبيق:
--   select polname, pg_get_expr(polqual, polrelid) as expr
--     from pg_policy where polrelid = 'realtime.messages'::regclass;
--   -- لازم تشوف سياسة user_channel_read من غير 'chat:%'،
--   -- وسياسة chat_members_can_receive زي ما هي.
--   -- من حساب A: اشترك في 'user:<A>' → بيوصل. في 'user:<B>' → مرفوض.
--   -- من حساب مش عضو: اشترك في 'chat:<id>' → مرفوض.

begin;

do $$
begin
  if exists (
    select 1 from information_schema.tables
     where table_schema = 'realtime' and table_name = 'messages'
  ) then
    execute 'drop policy if exists user_channel_read on realtime.messages';
    execute $policy$
      create policy user_channel_read on realtime.messages
        for select to authenticated
        using (
          realtime.messages.extension = 'broadcast'
          and realtime.topic() = 'user:' || (select auth.uid())::text
        );
    $policy$;
    raise notice 'user_channel_read: user:<uid> only';
  else
    raise notice 'realtime.messages مش موجود — مفيش سياسة تتغيّر هنا';
  end if;
end $$;

commit;

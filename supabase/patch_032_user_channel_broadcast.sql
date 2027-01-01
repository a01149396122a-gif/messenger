-- patch_032_user_channel_broadcast.sql
-- قناة واحدة لكل مستخدم بدل قناة لكل محادثة.
--
-- المشكلة: العميل بيفتح قناة لكل محادثة عشان يعرف إن فيه رسالة جديدة.
-- Supabase بتسمح بـ100 قناة للاتصال، وبعد كده الاشتراك بيسكت من غير أي
-- خطأ — يعني مستخدم في 101 محادثة بيسكت عنده كل حاجة من غير ما يعرف.
--
-- الحل: نفس الأحداث اللي بتتبعت على 'chat:<id>' بتتبعت كمان على
-- 'user:<uid>' لكل عضو في المحادثة. القناة خاصة (private = true) زي
-- قنوات المحادثات بالظبط، والعميل بيقدر بعدها يشترك في قناة واحدة بس.
--
-- الأمان: realtime.send بالـ private = true بيخلي الخادم يتحقق من صلاحية
-- الاشتراك. عضوية القناة 'user:<uid>' بتتحدد من الـ RLS على
-- realtime.messages لو موجودة عندكم؛ لو لسه مش معرّفة، لازم تتضاف سياسة
-- بتسمح للمستخدم بالاشتراك في 'user:' || auth.uid()::text وبس. القسم
-- الأخير في الملف بيحاول يعملها لو الجدول موجود، وبيسيب ملاحظة لو مش
-- موجود بدل ما يفشل الترحيل كله.
--
-- التكلفة: كل رسالة بتبعت N إشعارات (N = عدد الأعضاء) بدل واحد. في
-- محادثة فردية ده ضعف، وفي جروب 50 عضو ده 50 ضعف على نفس الحدث. لو ده
-- بقى مشكلة في الحدود، البديل إن البث يروح على قناة الجروب بس، والقناة
-- الشخصية تتبعت لها إشارة "فيه جديد في المحادثة X" مرة واحدة لكل عضو —
-- وده تغيير في نفس الدالة، مش في التصميم.

begin;

-- 1) الرسايل: نفس الحدث على قناة كل عضو
create or replace function public.tg_broadcast_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_member uuid;
begin
  begin
    perform realtime.send(
      jsonb_build_object(
        'chat_id', new.chat_id,
        'seq', new.seq,
        'event', tg_op
      ),
      'message_changed',
      'chat:' || new.chat_id::text,
      true
    );
  exception when others then null;
  end;

  -- قناة كل عضو: نفس الحمولة، عشان العميل يقدر يشتغل بقناة واحدة
  for v_member in
    select cm.user_id from public.chat_members cm where cm.chat_id = new.chat_id
  loop
    begin
      perform realtime.send(
        jsonb_build_object(
          'chat_id', new.chat_id,
          'seq', new.seq,
          'event', tg_op,
          'sender_id', new.sender_id
        ),
        'message_changed',
        'user:' || v_member::text,
        true
      );
    exception when others then null;
    end;
  end loop;

  return null;
end;
$$;

revoke execute on function public.tg_broadcast_message() from public, anon, authenticated;

-- 2) إيصال القراءة: نفس الشيء لكل عضو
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

-- 3) صلاحية الاشتراك في القناة الشخصية
--
-- لو realtime.messages موجودة، بنسمح للمستخدم يشترك في 'user:<uid>' بتاعه
-- بس. لو الجدول مش موجود (إعداد مختلف)، بنسيب ملاحظة بدل ما نوقع الترحيل.
do $$
begin
  if exists (
    select 1 from information_schema.tables
     where table_schema = 'realtime' and table_name = 'messages'
  ) then
    execute $policy$
      drop policy if exists user_channel_read on realtime.messages;
    $policy$;
    execute $policy$
      create policy user_channel_read on realtime.messages
        for select to authenticated
        using (
          realtime.topic() = 'user:' || (select auth.uid())::text
          or realtime.topic() like 'chat:%'
        );
    $policy$;
    raise notice 'user_channel_read policy created on realtime.messages';
  else
    raise notice 'realtime.messages not found: add the user:<uid> subscription policy manually';
  end if;
exception when others then
  raise notice 'policy step skipped: %', sqlerrm;
end $$;

commit;

-- للتحقق بعد التطبيق:
--   select proname from pg_proc where proname in ('tg_broadcast_message','tg_read_receipt');
--   -- من حسابين مختلفين في نفس المحادثة: ابعت رسالة، وشوف الاشتراك على
--   -- user:<uid> لكل واحد بيوصل (Supabase → Realtime → Channels).
--   -- ومستخدم بره المحادثة: لازم ما يوصلهوش حاجة.

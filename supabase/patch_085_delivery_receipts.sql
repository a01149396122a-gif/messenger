-- patch_085_delivery_receipts.sql
-- علامات التسليم الحقيقية: «وصلت لجهاز الطرف التاني» مش «السيرفر قبلها».
--
-- قبل كده كان فيه عدّاد واحد بس لكل عضو (last_read_seq)، والعميل كان
-- بيعتبر إن أي رسالة خدت seq = «وصلت» ويرسم لها ✓✓. يعني ✓✓ كانت بتظهر
-- بمجرد ما السيرفر يحفظ الرسالة، والطرف التاني ممكن يكون قافل النت أصلًا
-- ومشافش حاجة. مفيش أي مكان في القاعدة بيسجّل «الجهاز استلم».
--
-- دلوقتي لكل عضو عدّادين:
--   last_delivered_seq: آخر seq وصل لجهاز العضو (عميله هو اللي بلّغ).
--   last_read_seq:      آخر seq العضو فتح المحادثة وقرأه.
-- والفرق بينهم هو اللي بيرسم: ✓ واحدة / ✓✓ رمادي / ✓✓ أزرق.
--
-- التسليم مش سر زي القراءة: علامة «وصلت» في واتساب بتظهر حتى لو صاحب
-- الجهاز قافل علامات القراءة، فمفيش بوابة privacy_settings هنا.
--
-- الإضافة كلها إضافية: عمود جديد بقيمة افتراضية، دالتين جديدتين للسقف،
-- دالة بلاغ، وترحيل واحد للقراءة بيضمن الترتيب (قرأ ⟹ وصل). مفيش عمود
-- ولا دالة موجودة اتغير معناها، فالعميل القديم (0.3.129) بيكمل شغله زي
-- ما هو بالظبط: مش بيقرأ العمود الجديد ومش بينادي الدوال الجديدة.
--
-- متوافق مع القاعدة الحالية: mark_read الحي هو النسخة البسيطة (بتقيس
-- p_seq بسقف المحادثة وبتاخد greatest)، ومفيش دوال settings_* ولا جدول
-- private.settings_read_progress. فالبوابة هنا بتقرأ privacy_settings
-- مباشرة، والترحيل بيحافظ على جسم mark_read الحي بالحرف.

begin;

-- 1) العمود: بيبدأ من صفر لكل عضو، وبيتقدم بس.
alter table public.chat_members
  add column if not exists last_delivered_seq bigint not null default 0;

-- مش بيتقرأ ولا بيتكتب من العميل مباشرة: البوابة دالة mark_delivered،
-- والقراءة من دوال السقف. (patch_062 سحبت grants الجدول كلها أصلًا، والسحب
-- هنا صريح عشان لو حد رجّع grant بالغلط ما يبقاش العمود مكشوف.)
revoke select (last_delivered_seq), update (last_delivered_seq)
  on public.chat_members from public, anon, authenticated;

-- 2) بلاغ التسليم من جهاز المستقبِل.
create or replace function public.mark_delivered(p_chat uuid, p_seq bigint)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  viewer uuid := (select auth.uid());
  capped bigint;
  prior bigint;
begin
  if viewer is null then raise exception 'not signed in'; end if;
  select c.seq, m.last_delivered_seq into capped, prior
    from public.chats c join public.chat_members m on m.chat_id = c.id
   where c.id = p_chat and m.user_id = viewer
   for update of m;
  if not found then raise exception 'not a member'; end if;
  -- ما نعديش آخر رسالة في المحادثة، وما نرجعش لورا أبدًا حتى لو العميل
  -- بعت رقم أقدم (إعادة محاولة بعد إعادة تشغيل مثلًا).
  capped := least(capped, greatest(coalesce(p_seq, 0), 0));
  if capped <= coalesce(prior, 0) then return coalesce(prior, 0); end if;
  update public.chat_members set last_delivered_seq = capped
   where chat_id = p_chat and user_id = viewer;
  return capped;
end;
$$;
revoke all on function public.mark_delivered(uuid, bigint) from public, anon, authenticated;
grant execute on function public.mark_delivered(uuid, bigint) to authenticated;

-- 3) بث بلاغ التسليم لأعضاء المحادثة، زي بث القراءة بالظبط.
create or replace function public.tg_delivery_receipt()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_member uuid;
begin
  if new.last_delivered_seq is distinct from old.last_delivered_seq then
    begin
      perform realtime.send(
        jsonb_build_object(
          'user_id', new.user_id,
          'chat_id', new.chat_id,
          'last_delivered_seq', new.last_delivered_seq
        ),
        'delivery_receipt',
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
            'last_delivered_seq', new.last_delivered_seq
          ),
          'delivery_receipt',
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
revoke execute on function public.tg_delivery_receipt() from public, anon, authenticated;

drop trigger if exists chat_members_delivery_receipt on public.chat_members;
create trigger chat_members_delivery_receipt
  after update of last_delivered_seq on public.chat_members
  for each row execute function public.tg_delivery_receipt();

-- 4) القراءة بتزوّد التسليم معاها: اللي قرأ أكيد استلم.
--    نفس جسم mark_read الحي بالحرف + سطر التسليم.
create or replace function public.mark_read(p_chat uuid, p_seq bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_me uuid := (select auth.uid());
  v_chat_seq bigint;
  v_new bigint;
begin
  if v_me is null then raise exception 'not signed in'; end if;
  if not public.is_chat_member(p_chat) then raise exception 'not a member'; end if;
  -- بنحدّ الرقم بسقف المحادثة نفسها. من غير الحد ده، أي عميل يقدر يبعت
  -- رقم ضخم ويخلي حالته "مقروء" للأبد وعلامات القراءة بتاعت الطرف التاني تكذب.
  select seq into v_chat_seq from public.chats where id = p_chat;
  if v_chat_seq is null then raise exception 'chat not found'; end if;
  update public.chat_members set
      last_read_seq = greatest(
        coalesce(last_read_seq, 0),
        least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
      ),
      -- قرأ ⟹ استلم: التسليم ما يقلش عن القراءة أبدًا.
      last_delivered_seq = greatest(
        coalesce(last_delivered_seq, 0),
        least(greatest(coalesce(p_seq, 0), 0), v_chat_seq)
      )
    where chat_id = p_chat and user_id = v_me
    returning last_read_seq into v_new;
  return coalesce(v_new, 0);
end;
$$;
revoke all on function public.mark_read(uuid,bigint) from public, anon, authenticated;
grant execute on function public.mark_read(uuid,bigint) to authenticated;

-- 5) سقف التسليم للمحادثة: فردي = الطرف التاني، جروب = أضعف عضو
--    (أقل رقم وصل عندهم كلهم) — نفس منطق واتساب.
create or replace function public.chat_delivery_ceiling(p_chat uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select case
    when c.type = 'group' then coalesce((
      select min(cm.last_delivered_seq)
        from public.chat_members cm
       where cm.chat_id = c.id and cm.user_id <> (select auth.uid())), 0)
    else coalesce((
      select max(cm.last_delivered_seq)
        from public.chat_members cm
       where cm.chat_id = c.id and cm.user_id <> (select auth.uid())), 0)
  end
  from public.chats c
  where c.id = p_chat
    and public.is_chat_member(p_chat)
    and (select auth.uid()) is not null;
$$;
revoke all on function public.chat_delivery_ceiling(uuid) from public, anon, authenticated;
grant execute on function public.chat_delivery_ceiling(uuid) to authenticated;

-- 6) سقف القراءة، بنفس القواعد بس مع بوابة الخصوصية:
--    فردي = الطرف التاني (لو قافل القراءة يبقى مفيش أزرق).
--    جروب = أقل رقم بين الأعضاء اللي بيشاركوا علامات القراءة. العضو اللي
--    قافل علاماته مش بيمنع الباقي (وإلا العلامة كانت هتفضل رمادية للأبد)،
--    ومش بيتكشف حالته برضه.
create or replace function public.chat_read_ceiling(p_chat uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select case
    when c.type = 'group' then coalesce((
      select min(cm.last_read_seq)
        from public.chat_members cm
        left join public.privacy_settings ps on ps.user_id = cm.user_id
       where cm.chat_id = c.id
         and cm.user_id <> (select auth.uid())
         and coalesce(ps.read_receipts, true)), 0)
    else coalesce((
      select max(case when coalesce(ps.read_receipts, true) then cm.last_read_seq else 0 end)
        from public.chat_members cm
        left join public.privacy_settings ps on ps.user_id = cm.user_id
       where cm.chat_id = c.id and cm.user_id <> (select auth.uid())), 0)
  end
  from public.chats c
  where c.id = p_chat
    and public.is_chat_member(p_chat)
    and (select auth.uid()) is not null;
$$;
revoke all on function public.chat_read_ceiling(uuid) from public, anon, authenticated;
grant execute on function public.chat_read_ceiling(uuid) to authenticated;

commit;

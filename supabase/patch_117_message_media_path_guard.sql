-- patch_117_message_media_path_guard.sql
--
-- الثغرة: قراءة ميديا محادثة مش بتاعتك بمسار تعرفه.
--
-- patch_088 فتح قراءة أي أوبجكت في chat-media لأي عضو في محادثة **فيها رسالة
-- حيّة** مسارها هو نفس المسار (ده اللي بيخلي التحويل يحفظ نفس الملف). الشرط
-- كله بيتحقق من `messages.metadata ->> 'path'` — والـmetadata دي العميل بيكتبها
-- بنفسه: `grant insert (…, metadata, …) on public.messages to authenticated`
-- (patch_002)، وRLS بتاعة الإدخال بتتحقق من المرسل/العضوية/النوع بس، مش من
-- المسار. يعني أي مستخدم مفعّل يقدر يبعت رسالة في أي محادثة هو عضو فيها،
-- وmetadata.path فيها مسار ملف في محادثة تانية، وبعد كده يقرا الملف ده
-- من الباكت (storage policy بتاعت patch_088 بقت شايفاه «مرجع شرعي»).
--
-- الشرط الوحيد على المهاجم إنه يعرف المسار بالظبط (chat/<chat_id>/<uid>/<file>).
-- والمسار بيتسرّب بشكل طبيعي: الرسالة المحوّلة بتحمل مسار المحادثة الأصلية في
-- metadata، وكل أعضاء المحادثة الجديدة بيشوفوها. يعني مسار من محادثة خاصة
-- بيتعرض لمجموعة كاملة، وبعد كده أي حد في المجموعة يقدر يعمل «مرجع» لنفسه.
-- الاعتماد على إن الاسم صعب التخمين مش تحويز: الشرط اللي في الـpolicy هو
-- بيانات كتبها المستخدم، فهو بيزوّر التصريح بنفسه.
--
-- الإصلاح (منع عند المصدر): تريجر BEFORE INSERT على messages بيتحقق إن
-- metadata.path / metadata.thumb لو كان مسار في chat-media فإما:
--   (أ) صاحب المجلد هو المرسل نفسه (chat/…/<sender>/…)، أو
--   (ب) فيه رسالة حيّة بالفعل في محادثة المرسل بتحمل نفس المسار (تحويل حقيقي).
-- غير كده الإدراج بيترفض. النتيجة إن الـpolicy بترجع تشتغل على بيانات
-- اتحققت في السيرفر وقت الكتابة، مش على تصريح من العميل.
--
-- وكمان الـpolicy نفسها: بقت بتحسب metadata.thumb (صور الفيديو المصغّرة كانت
-- بتقع من التحويل)، وبقت بتشترط إن الرسالة المرجعية **لسه حيّة** (مش منتهية)
-- — الرسالة اللي اختفت ما تفعّلش قراءة.
--
-- اللي ممكن يتأثر: تحويل ميديا من محادثة المستخدم خرج منها. لو الرسالة الأصلية
-- اختفت أو اتمسحت قبل التحويل، الإدراج بيرجع 42501 والعميل بيعرض فشل إرسال
-- (بدل ما يحفظ مرجع لميديا هو أصلًا مش قادر يقراها).
--
-- مفيش تعديل على metadata في UPDATE أصلًا: العميل عنده grant على
-- (content, edited_at, deleted_at) بس، فالـINSERT هو الباب الوحيد.
--
-- تصحيح (2026-12-23) — تاني: مسار الملصق <uid>/<pack_id>/<file> هو 3 مقاطع
-- زي مسار ميديا المحادثة القديم بالظبط. من غير تفريق، التريجر كان هيرفض
-- **كل رسالة ملصق** (chat_screen.dart:4713 بيكتب metadata.path للملصقات).
-- التفريق دلوقتي: مقطع تاني = المرسل → ميديا محادثة رفعها هو؛ نوع الرسالة
-- 'sticker' ومقطع أول = المرسل → ملصق بتاعه. غير كده بيمشي على فحص التحويل.
--
-- تصحيح (2026-12-23): الفحص الأول كان بيقبل بس المسارات اللي بادئها 'chat/'.
-- ده شكل مسارات B2. الأوبجكتات القديمة في باكت Supabase اسمها
-- '<chat_id>/<uid>/<file>' — من غير 'chat/' — فكانت بتعدّي من غير فحص،
-- والثغرة تفضل مفتوحة على القديم. دلوقتي الشكلين بيتفحصوا.
--
-- تصحيح (2026-12-23) — تالت: الملصقات المدمجة (Fluent) مسارها أصل جوه التطبيق
-- `assets/stickers/<pack>/<file>` — 4 مقاطع بادئتها 'assets'، مش 3 مقاطع زي
-- ملصقات السيرفر. الحزمة الحيّة فيها ٥ رسائل بالشكل ده، واختبار التريجر رفضها
-- (42501) — يعني كل إرسال ملصق مدمج كان هيفشل. دلوقتي type='sticker' + مسار
-- بادئته 'assets/' بيعدّي من غير فحص تحويل. باقي الأشكال الحيّة (chat-media
-- بالشكلين، thumb الفيديو، ملصقات السيرفر، مسارات status/avatar) اتفحصت كلها
-- على القاعدة الحيّة وبتعدّي.
--
-- آمن يتشغّل أكتر من مرة. التراجع: drop trigger messages_guard_media_path +
-- إعادة سياسة patch_088 زي ما هي.

begin;

create or replace function public.tg_guard_message_media_path()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_refs  text[];
  v_ref   text;
  v_parts text[];
begin
  -- الرسائل اللي بيحطها السيرفر (sender_id فاضي بعد حذف حساب) مش بتتحقق.
  -- RLS بتاعة الإدخال بتمنع العميل يدخل sender_id فاضي، فالباب ده للسيرفر بس.
  if new.sender_id is null then
    return new;
  end if;

  v_refs := array[
    nullif(btrim(coalesce(new.metadata ->> 'path', '')), ''),
    nullif(btrim(coalesce(new.metadata ->> 'thumb', '')), '')
  ];

  foreach v_ref in array v_refs
  loop
    continue when v_ref is null;

    -- شكلين للمسار، والاتنين بيتحفظوا في metadata.path زي ما هما بالحرف:
    --   B2 (الحالي):          chat/<chat_id>/<uid>/<file>
    --   باكت Supabase (قديم): <chat_id>/<uid>/<file>
    -- الفحص القديم كان بيعدّي أي مسار مش بادئ بـ'chat/' — يعني كل الأوبجكتات
    -- القديمة كانت بتعدّي من غير أي فحص، والثغرة كانت مفتوحة زي ما هي.
    -- مسار فيه `..` أو `//` أو بادئة `/` مش مسار أوبجكت حقيقي. الرفض هنا
    -- مقصود بدل ما نفسّره: split_part على مسار بادئته `/` بيرجّع أول مقطع
    -- فاضي، وده بيقلب معنى المقاطع.
    if v_ref like '/%'
       or position('//' in v_ref) > 0
       or position('..' in v_ref) > 0 then
      raise exception 'media path not allowed: %', v_ref using errcode = '42501';
    end if;

    v_parts := string_to_array(v_ref, '/');

    if v_parts[1] in ('status', 'avatar') and array_length(v_parts, 1) = 3 then
      continue;  -- مش مسار ميديا محادثة

    elsif v_parts[1] = 'chat' and array_length(v_parts, 1) = 4 then
      -- B2: chat/<chat_id>/<uid>/<file>
      -- الرفع المباشر لازم يطابق المحادثة اللي الرسالة بتتبعت فيها **و**
      -- مجلد المرسل. المطابقة بمجلد المرسل لوحدها بتسمح لعضو اتشال من محادثة
      -- إنه يعيد استخدام مسار ملف كان رفعه فيها ويبعته في محادثة تانية —
      -- فيعدّي من غير فحص التحويل، وكل أعضاء المحادثة الجديدة يقراوه عبر
      -- media-read-url.
      if new.type <> 'sticker'
         and v_parts[2] = new.chat_id::text
         and v_parts[3] = new.sender_id::text then
        continue;
      end if;

    elsif new.type = 'sticker' and v_parts[1] = 'assets' then
      -- ملصق مدمج (Fluent): مساره أصل جوه التطبيق (assets/stickers/...)، مش
      -- أوبجكت في الباكت. الاختبار على القاعدة الحيّة رفض الشكل ده قبل كده،
      -- يعني كل إرسال ملصق مدمج كان هيفشل بـ42501. المسار ده مش بيوصل لأي
      -- ميديا مستخدم، فالإعفاء مش بيفتح باب.
      continue;

    elsif array_length(v_parts, 1) = 3 then
      -- 3 مقاطع ليها معنيين، والفرق بينهم مش في الشكل:
      --   <chat_id>/<uid>/<file>  ميديا محادثة (باكت Supabase القديم)
      --   <uid>/<pack_id>/<file>  ملصق (chat_screen.dart:4713 بيكتب
      --                           metadata.path لرسالة نوعها 'sticker')
      if new.type <> 'sticker'
         and v_parts[1] = new.chat_id::text
         and v_parts[2] = new.sender_id::text then
        continue;  -- ميديا محادثة رفعها المرسل نفسه في نفس المحادثة
      end if;

      if new.type = 'sticker' and v_parts[1] = new.sender_id::text then
        continue;  -- ملصق في مجلد صاحبه
      end if;

    else
      -- شكل مش معروف: بنرفضه بدل ما نعدّيه.
      raise exception 'media path not allowed: %', v_ref using errcode = '42501';
    end if;

    -- تحويل: لازم تكون فيه رسالة حيّة بنفس المسار في محادثة المرسل عضو فيها.
    if exists (
      select 1
        from public.messages m
        join public.chat_members cm
          on cm.chat_id = m.chat_id
         and cm.user_id = new.sender_id
       where m.deleted_at is null
         and (m.expires_at is null or m.expires_at > now())
         and (m.metadata ->> 'path' = v_ref or m.metadata ->> 'thumb' = v_ref)
    ) then
      continue;
    end if;

    raise exception 'media path not allowed: %', v_ref using errcode = '42501';
  end loop;

  return new;
end;
$$;

revoke execute on function public.tg_guard_message_media_path() from public, anon, authenticated;

drop trigger if exists messages_guard_media_path on public.messages;
create trigger messages_guard_media_path
  before insert on public.messages
  for each row execute function public.tg_guard_message_media_path();

-- ============================================================
-- نفس الشرط في الـpolicy: مرجع حيّ + صور مصغّرة + مسارات صحيحة
-- ============================================================

drop policy if exists chat_media_select_forwarded on storage.objects;
create policy chat_media_select_forwarded on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-media'
    and exists (
      select 1
        from public.messages m
        join public.chat_members cm on cm.chat_id = m.chat_id
       where cm.user_id = (select auth.uid())
         and m.deleted_at is null
         and (m.expires_at is null or m.expires_at > now())
         and (m.metadata ->> 'path' = storage.objects.name
              or m.metadata ->> 'thumb' = storage.objects.name)
    )
  );

commit;

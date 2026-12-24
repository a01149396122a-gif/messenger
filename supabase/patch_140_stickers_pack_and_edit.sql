-- patch_140_stickers_pack_and_edit.sql
-- «إضافة ملصق لحزمة تانية» + «تعديل ملصق». NOT APPLIED — الملف بس، للمراجعة
-- والتطبيق من صاحب الريبو.
--
-- بيبني على patch_023_stickers.sql (الجداول) وpatch_123 (sticker_packs.deleted_at)
-- ومش بيعيد تعريف حاجة فيهم.
--
-- الشكل:
--   ١) `unique (path)` على public.stickers بيتفك، وبيتحل محله
--      `unique (pack_id, path)`.
--      ليه: المسار في التخزين واحد لكل ملف، والملصق اللي بيتضاف لحزمة تانية
--      **نفس الملف** بنفس المسار — مش نسخة. القيد القديم كان بيمنع الصف
--      التاني، فإضافة ملصق لحزمة كانت مستحيلة على مستوى الجدول.
--      مفيش نسخ لملف التخزين: الملف واحد، وصفّين في الجدول بيشاوروا عليه.
--      حذف الملصق من الحزمة التانية (patch_023 stickers_delete_own) بيمسح
--      الصف بس، والملف بيفضل — فالرسايل القديمة ما بتتكسرش.
--
--   ٢) add_sticker_to_pack(p_sticker, p_pack) → uuid
--      بتنسخ صف الملصق لحزمة **يملكها المستدعي**، بترتيب آخر الحزمة،
--      وبترجّع id الصف في الحزمة الهدف. لو الملصق موجود فيها خلاص بترجّع
--      صفه من غير ما تعمل حاجة (idempotent)، و`on conflict do nothing`
--      بيغطّي نفس اللحظة من جهازين.
--
--   ٣) `grant update (emojis, position)` + سياسة `stickers_update_own`
--      التعديل على عمودين بس: الإيموجي/الوسوم والترتيب. المسار والصورة
--      مش قابلين للتعديل من العميل — صف بيتغيّر مساره بيكسر الرسايل اللي
--      اتبعتت بيه.
--
--   ٤) sticker_edit_capabilities() → jsonb
--      الشيت بيقرأ منها قبل ما يرسم بند «إضافة إلى حزمة الملصقات» وبند
--      «تعديل». البند اللي بيظهر وبيفشل أسوأ من بند مش موجود، فالسؤال
--      بيتسأل مرة واحدة: هل الدالة موجودة؟ هل الصلاحية موجودة؟ هل السياسة
--      موجودة؟ أي «لأ» = البندين ما بيظهروش خالص. ولو الباتش ده نفسه مش
--      مطبَّق، الدالة دي مش موجودة، والعميل بيترجم فشل النداء لـ«مفيش
--      إمكانيات».
--
-- آمن يتشغّل أكتر من مرة: كل خطوة بدها شرط (`if not exists` أو DO block).

begin;

-- ------------------------------------------------------------
-- ١) فك unique(path) ووضع unique (pack_id, path)
-- ------------------------------------------------------------
-- القيد اللي patch_023 عمله اسمه الافتراضي stickers_path_key، بس مش
-- مضمون: ممكن يكون اتسمّى غير كده أو اتحوّل لفهرس. عشان كده بنلاقي أي قيد
-- أو فهرس unique على عمود path لوحده ونشيله، مش بنعتمد على اسم.
do $$
declare
  v_path_attnum smallint;
  v_name        text;
begin
  select a.attnum into v_path_attnum
    from pg_attribute a
   where a.attrelid = 'public.stickers'::regclass
     and a.attname = 'path'
     and not a.attisdropped;

  if v_path_attnum is null then
    raise exception 'public.stickers.path مش موجود — شكل الجدول مش زي patch_023';
  end if;

  -- قيود unique اللي على عمود path لوحده.
  for v_name in
    select c.conname
      from pg_constraint c
     where c.conrelid = 'public.stickers'::regclass
       and c.contype = 'u'
       and c.conkey = array[v_path_attnum]
  loop
    execute format('alter table public.stickers drop constraint %I', v_name);
  end loop;

  -- فهارس unique مستقلة على نفس العمود (لو القيد اتحوّل لفهرس يوم).
  for v_name in
    select i.relname
      from pg_index x
      join pg_class i on i.oid = x.indexrelid
     where x.indrelid = 'public.stickers'::regclass
       and x.indisunique
       and x.indpred is null
       and x.indexprs is null
       and x.indnkeyatts = 1
       and x.indkey[0] = v_path_attnum
  loop
    execute format('drop index if exists public.%I', v_name);
  end loop;

  -- القيد الجديد: نفس المسار مسموح في حزمتين، وممنوع مرتين في نفس الحزمة.
  if not exists (
    select 1
      from pg_constraint c
     where c.conrelid = 'public.stickers'::regclass
       and c.contype = 'u'
       and (
         select array_agg(a.attname order by a.attname)
           from pg_attribute a
          where a.attrelid = c.conrelid
            and a.attnum = any (c.conkey)
       ) = array['pack_id', 'path']::name[]
  ) then
    alter table public.stickers
      add constraint stickers_pack_id_path_key unique (pack_id, path);
  end if;
end;
$$;

-- ------------------------------------------------------------
-- ٢) إضافة ملصق موجود لحزمة
-- ------------------------------------------------------------
-- security definer + search_path فاضي (زي patch_123/124): الدالة بتقرا
-- الملصق المصدر مهما كانت RLS، فكل شرط وصول مكتوب جوّاها صريح، وكل اسم
-- مكتوب بالكامل بـ public.
create or replace function public.add_sticker_to_pack(p_sticker uuid, p_pack uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me     uuid := (select auth.uid());
  v_path   text;
  v_emojis text;
  v_pos    int;
  v_new    uuid;
begin
  if v_me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;

  if p_sticker is null or p_pack is null then
    raise exception 'sticker and pack are required' using errcode = '22023';
  end if;

  -- الملصق المصدر: لازم أكون شايفه — صاحب حزمته أو مركّبها.
  select s.path, s.emojis
    into v_path, v_emojis
    from public.stickers s
    join public.sticker_packs sp on sp.id = s.pack_id
   where s.id = p_sticker
     and (
       sp.owner_id = v_me
       or exists (
         select 1
           from public.user_sticker_packs u
          where u.pack_id = sp.id
            and u.user_id = v_me
       )
     );

  if v_path is null then
    raise exception 'sticker not found' using errcode = '42501';
  end if;

  -- الحزمة الهدف: بتاعتي أنا، ومش ممسوحة. ده الشرط اللي بيمنع الإضافة
  -- لحزمة حد تاني.
  perform 1
     from public.sticker_packs tp
    where tp.id = p_pack
      and tp.owner_id = v_me
      and tp.deleted_at is null;

  if not found then
    raise exception 'pack not yours' using errcode = '42501';
  end if;

  -- موجود خلاص في الهدف؟ نرجّع صفه. الضغط مرتين على نفس الاختيار مش خطأ.
  select s.id into v_new
    from public.stickers s
   where s.pack_id = p_pack
     and s.path = v_path;

  if v_new is not null then
    return v_new;
  end if;

  -- آخر الحزمة. coalesce(max+1, 0): أول ملصق بياخد 0.
  select coalesce(max(s.position) + 1, 0)
    into v_pos
    from public.stickers s
   where s.pack_id = p_pack;

  insert into public.stickers (pack_id, path, emojis, position)
  values (p_pack, v_path, v_emojis, v_pos)
  on conflict (pack_id, path) do nothing
  returning id into v_new;

  if v_new is null then
    -- طلب تاني سبقنا في نفس اللحظة: الصف موجود، نرجّعه.
    select s.id into v_new
      from public.stickers s
     where s.pack_id = p_pack
       and s.path = v_path;
  end if;

  if v_new is null then
    raise exception 'could not add sticker' using errcode = 'P0001';
  end if;

  return v_new;
end;
$$;

revoke all on function public.add_sticker_to_pack(uuid, uuid) from public, anon;
grant execute on function public.add_sticker_to_pack(uuid, uuid) to authenticated;

-- ------------------------------------------------------------
-- ٣) صلاحية التعديل وسياستها
-- ------------------------------------------------------------
-- عمودين بس. من غير `path` و`pack_id` و`id`: تعديل المسار بيكسر كل رسالة
-- اتبعتت بالملصق، لأن العارض بيقرا الملف من المسار المخزّن في الرسالة.
grant update (emojis, position) on public.stickers to authenticated;

drop policy if exists stickers_update_own on public.stickers;
create policy stickers_update_own on public.stickers
  for update to authenticated
  using (
    exists (
      select 1 from public.sticker_packs p
       where p.id = stickers.pack_id
         and p.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.sticker_packs p
       where p.id = stickers.pack_id
         and p.owner_id = (select auth.uid())
    )
  );

-- ------------------------------------------------------------
-- ٤) إمكانيات الشيت
-- ------------------------------------------------------------
-- دالة قراءة بس، بتتنفّذ بصلاحية المالك عشان تقدر تسأل pg_catalog عن
-- الدالة والصلاحية. مفيش بيانات مستخدم جوّاها.
create or replace function public.sticker_edit_capabilities()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'add_to_pack', exists (
      select 1
        from pg_proc pr
        join pg_namespace n on n.oid = pr.pronamespace
       where n.nspname = 'public'
         and pr.proname = 'add_sticker_to_pack'
    ),
    'edit_sticker',
      coalesce(has_column_privilege('authenticated', 'public.stickers', 'emojis', 'UPDATE'), false)
      and coalesce(has_column_privilege('authenticated', 'public.stickers', 'position', 'UPDATE'), false)
      and exists (
        select 1
          from pg_policies pol
         where pol.schemaname = 'public'
           and pol.tablename = 'stickers'
           and pol.policyname = 'stickers_update_own'
      )
  );
$$;

revoke all on function public.sticker_edit_capabilities() from public, anon;
grant execute on function public.sticker_edit_capabilities() to authenticated;

commit;

-- التحقق بعد التطبيق:
--   ١) القيد القديم اتشال والجديد موجود:
--      select conname, pg_get_constraintdef(oid) from pg_constraint
--       where conrelid = 'public.stickers'::regclass and contype = 'u';
--      -- المتوقع: stickers_pack_id_path_key | UNIQUE (pack_id, path)
--
--   ٢) الدالة والصلاحية:
--      select public.sticker_edit_capabilities();
--      -- المتوقع: {"add_to_pack": true, "edit_sticker": true}
--
--   ٣) الإضافة (كعميل authenticated، بحزمة بتاعتي وحزمة تانية بتاعتي):
--      select public.add_sticker_to_pack('<sticker>', '<my_other_pack>');
--      select pack_id, path, position from public.stickers
--       where pack_id = '<my_other_pack>';   -- نفس المسار، صف جديد
--      -- الحزمة بتاعة حد تاني:
--      select public.add_sticker_to_pack('<sticker>', '<not_my_pack>');
--      -- المتوقع: ERROR 42501 pack not yours
--
--   ٤) التعديل:
--      update public.stickers set emojis = '😀' where id = '<sticker>';
--      -- المتوقع: UPDATE 1
--      update public.stickers set path = 'x' where id = '<sticker>';
--      -- المتوقع: ERROR 42501 permission denied (عمود مش ممنوح)
--
--   ٥) anon: كل النداءات مرفوضة (revoke فوق).

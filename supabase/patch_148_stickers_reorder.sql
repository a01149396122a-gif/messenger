-- patch_148_stickers_reorder.sql
-- ترتيب الملصقات داخل الحزمة. NOT APPLIED — الملف بس، للمراجعة والتطبيق.
--
-- بيبني على patch_140 (اللي عمل add_sticker_to_pack وgrant update (emojis,
-- position) وsticker_edit_capabilities).
--
-- الشكل:
--   * reorder_pack_stickers(p_pack, p_stickers): بتكتب `position` لكل ملصق
--     في الحزمة بترتيب المصفوفة (0..n-1). صاحب الحزمة بس.
--   * sticker_edit_capabilities() بتتعاد بنفس المفاتيح القديمة + مفتاح
--     `reorder`، عشان الشيت يخفي «ترتيب الملصقات» لو الباتش ده مش مطبَّق.
--
-- ليه RPC مش تحديث صف صف من العميل: الترتيب اللي بيتبني بـ n تحديث منفصل
-- بيقف في النص لو الشبكة قطعت ويسيب ترتيب مكرر. الدالة بتكتب الكل في جملة
-- واحدة، وبتتحقق الأول إن كل الـids بتاعة الحزمة فعلًا — فمفيش ترتيب ناقص.
--
-- آمن يتشغّل أكتر من مرة: create or replace.

begin;

create or replace function public.reorder_pack_stickers(
  p_pack uuid,
  p_stickers uuid[]
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me     uuid := (select auth.uid());
  v_count  int  := coalesce(array_length(p_stickers, 1), 0);
  v_unique int;
  v_rows   int;
begin
  if v_me is null then
    raise exception 'unauthorized' using errcode = '42501';
  end if;

  if p_pack is null then
    raise exception 'pack required' using errcode = '22023';
  end if;

  if v_count = 0 then
    return;
  end if;

  -- سقف بسيط: حزمة أكبر من كده مش ترتيب، ده استدعاء بايظ.
  if v_count > 500 then
    raise exception 'too many stickers' using errcode = '22023';
  end if;

  -- نفس الملصق مرتين = ترتيب مش متعرّف.
  select count(distinct t.id) into v_unique
    from unnest(p_stickers) as t(id);
  if v_unique <> v_count then
    raise exception 'duplicate sticker ids' using errcode = '22023';
  end if;

  -- الحزمة بتاعتي أنا.
  perform 1
     from public.sticker_packs p
    where p.id = p_pack
      and p.owner_id = v_me
      and p.deleted_at is null;
  if not found then
    raise exception 'pack not yours' using errcode = '42501';
  end if;

  -- كل الـids لازم تكون في الحزمة دي، وإلا بنرفض الطلب كله بدل ما نكتب
  -- ترتيب ناقص.
  select count(*) into v_rows
    from public.stickers s
   where s.pack_id = p_pack
     and s.id = any (p_stickers);
  if v_rows <> v_count then
    raise exception 'sticker not in pack' using errcode = '22023';
  end if;

  with ordered as (
    select t.id, (t.ord - 1)::int as new_pos
      from unnest(p_stickers) with ordinality as t(id, ord)
  )
  update public.stickers s
     set position = o.new_pos
    from ordered o
   where s.id = o.id
     and s.pack_id = p_pack;
end;
$$;

revoke all on function public.reorder_pack_stickers(uuid, uuid[]) from public, anon;
grant execute on function public.reorder_pack_stickers(uuid, uuid[]) to authenticated;

-- ------------------------------------------------------------
-- تعديل الإيموجي في كل حزم المستخدم
-- ------------------------------------------------------------
-- الإيموجي صفة الملف مش صفة الصف: الملصق الواحد ممكن يكون في كذا حزمة
-- بصفوف مختلفة ونفس المسار. التحديث الصف-بصف كان بيخلي نسخة الحزمة دي
-- تتغير والباقي لأ — والبحث في الملصقات بيلاقي نتيجة مختلفة حسب التاب.
-- الدالة دي بتكتب النص على كل صفوف نفس المسار في حزم المستخدم، وبرضه
-- بترفض لو الملصق مش من حزمه.
create or replace function public.set_sticker_emojis(
  p_sticker uuid,
  p_emojis text
)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me     uuid := (select auth.uid());
  v_path   text;
  v_len    int;
  v_count  int;
begin
  if v_me is null then
    raise exception 'unauthorized' using errcode = '42501';
  end if;

  if p_sticker is null then
    raise exception 'sticker required' using errcode = '22023';
  end if;

  v_len := coalesce(char_length(btrim(coalesce(p_emojis, ''))), 0);
  if v_len > 60 then
    raise exception 'emojis too long' using errcode = '22023';
  end if;

  -- الملصق لازم يكون في حزمة بتاعتي.
  select s.path into v_path
    from public.stickers s
    join public.sticker_packs p on p.id = s.pack_id
   where s.id = p_sticker
     and p.owner_id = v_me;
  if v_path is null then
    raise exception 'sticker not yours' using errcode = '42501';
  end if;

  update public.stickers s
     set emojis = btrim(coalesce(p_emojis, ''))
    from public.sticker_packs p
   where p.id = s.pack_id
     and p.owner_id = v_me
     and s.path = v_path;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.set_sticker_emojis(uuid, text) from public, anon;
grant execute on function public.set_sticker_emojis(uuid, text) to authenticated;

-- نفس دالة patch_140، بزيادة مفتاح reorder.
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
      ),
    'reorder', exists (
      select 1
        from pg_proc pr
        join pg_namespace n on n.oid = pr.pronamespace
       where n.nspname = 'public'
         and pr.proname = 'reorder_pack_stickers'
    ),
    'edit_all_packs', exists (
      select 1
        from pg_proc pr
        join pg_namespace n on n.oid = pr.pronamespace
       where n.nspname = 'public'
         and pr.proname = 'set_sticker_emojis'
    )
  );
$$;

revoke all on function public.sticker_edit_capabilities() from public, anon;
grant execute on function public.sticker_edit_capabilities() to authenticated;

commit;

-- التحقق بعد التطبيق:
--   select public.sticker_edit_capabilities();
--   -- المتوقع: {"add_to_pack": true, "edit_sticker": true, "reorder": true, "edit_all_packs": true}
--
--   -- كعميل authenticated على حزمة بتاعتي:
--   select public.reorder_pack_stickers('<pack>', array['<s2>','<s1>']::uuid[]);
--   select id, position from public.stickers
--    where pack_id = '<pack>' order by position;
--   -- المتوقع: <s2> = 0 و<s1> = 1
--
--   -- حزمة مش بتاعتي:
--   select public.reorder_pack_stickers('<not_my_pack>', array['<s1>']::uuid[]);
--   -- المتوقع: ERROR 42501 pack not yours
--
--   -- id مش في الحزمة:
--   select public.reorder_pack_stickers('<my_pack>', array['<sticker_from_other_pack>']::uuid[]);
--   -- المتوقع: ERROR 22023 sticker not in pack

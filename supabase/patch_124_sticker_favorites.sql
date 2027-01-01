-- patch_124_sticker_favorites.sql
-- مفضلة الملصقات + ترتيب حزم المستخدم.
--
-- بيبني على patch_023_stickers.sql ومش بيعيد تعريف أي حاجة فيه:
--   public.sticker_packs(id, owner_id, name, publisher, tray_path, animated, created_at)
--   public.stickers(id, pack_id, path, emojis, position)
--   public.user_sticker_packs(user_id, pack_id, installed_at)
--
-- مش بيلمس patch_123 (اللي بيضيف sticker_packs.deleted_at وRPC الحذف):
-- ده بتاع PR #89 واتطبق قبله. العميل بيقرا deleted_at عادي في
-- installedPacks() وبيشيل الحزم الممسوحة من القايمة.
--
-- الشكل:
--   * public.sticker_favorites      صف لكل (مستخدم، ملصق) — المفضلة بتتزامن
--                                   بين أجهزة نفس المستخدم، مش محلية.
--   * user_sticker_packs.sort_order ترتيب الحزم عند المستخدم (العمود الجديد).
--   * reorder_user_sticker_packs()  RPC بيكتب الترتيب لصفوف المستخدم الحالي بس.
--
-- ملاحظة: ترتيب الملصقات جوه الحزمة عمره ما اتغيّر هنا — ده stickers.position
-- وبيملكه صاحب الحزمة (patch_023)، مش المستخدم اللي مركّبها.

begin;

-- ------------------------------------------------------------
-- 1) جدول المفضلة
-- ------------------------------------------------------------
create table if not exists public.sticker_favorites (
  user_id    uuid not null references auth.users (id) on delete cascade,
  sticker_id uuid not null references public.stickers (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, sticker_id)
);

-- المفضلة بتتقرا دايمًا «الأحدث إضافةً الأول» لمستخدم واحد.
create index if not exists sticker_favorites_user_created_idx
  on public.sticker_favorites (user_id, created_at desc);

-- ------------------------------------------------------------
-- 2) RLS والصلاحيات
-- ------------------------------------------------------------
alter table public.sticker_favorites enable row level security;

revoke all on table public.sticker_favorites from public, anon, authenticated;
grant select, insert, delete on table public.sticker_favorites to authenticated;

-- نفس أسلوب patch_023: (select auth.uid()) عشان يتقيّم مرة واحدة للاستعلام
-- بدل مرة لكل صف (initplan).
drop policy if exists sticker_favorites_select_own on public.sticker_favorites;
create policy sticker_favorites_select_own on public.sticker_favorites
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists sticker_favorites_insert_own on public.sticker_favorites;
create policy sticker_favorites_insert_own on public.sticker_favorites
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists sticker_favorites_delete_own on public.sticker_favorites;
create policy sticker_favorites_delete_own on public.sticker_favorites
  for delete to authenticated
  using (user_id = (select auth.uid()));

-- ------------------------------------------------------------
-- 3) عمود الترتيب
-- ------------------------------------------------------------
-- مش بنلمس أي عمود تاني في الجدول ده.
alter table public.user_sticker_packs
  add column if not exists sort_order int not null default 0;

-- ------------------------------------------------------------
-- 4) RPC إعادة الترتيب
--
-- security definer + search_path فاضي: الدالة بتتخطى RLS عشان تحدّث كل
-- الصفوف في جملة واحدة (تحديث صف صف من العميل ممكن يوقف في النص ويسيب
-- ترتيب مكرر)، وبالتالي كل اسم جوه الدالة مكتوب بالكامل بـ public.
-- ------------------------------------------------------------
create or replace function public.reorder_user_sticker_packs(p_packs uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_count  int  := coalesce(array_length(p_packs, 1), 0);
  v_unique int;
begin
  if v_uid is null then
    raise exception 'unauthorized' using errcode = '42501';
  end if;

  if v_count = 0 then
    return;
  end if;

  -- سقف بسيط: قايمة أطول من كده مش ترتيب حزم، ده استدعاء بايظ.
  if v_count > 200 then
    raise exception 'too many packs' using errcode = '22023';
  end if;

  -- نفس الحزمة مرتين في المصفوفة معناها ترتيب مش متعرّف؛ بنرفض بدل ما
  -- نختار آخر ظهور بالصدفة.
  select count(distinct pack_id) into v_unique
    from unnest(p_packs) as t(pack_id);
  if v_unique <> v_count then
    raise exception 'duplicate pack ids' using errcode = '22023';
  end if;

  with ordered as (
    select t.pack_id, (t.ord - 1)::int as new_order
      from unnest(p_packs) with ordinality as t(pack_id, ord)
  )
  update public.user_sticker_packs usp
     set sort_order = o.new_order
    from ordered o
   where usp.user_id = v_uid
     and usp.pack_id = o.pack_id;
end;
$$;

revoke all on function public.reorder_user_sticker_packs(uuid[])
  from public, anon, authenticated;
grant execute on function public.reorder_user_sticker_packs(uuid[]) to authenticated;

commit;

-- التحقق بعد التطبيق:
--   select count(*) from public.sticker_favorites;                       -- 0
--   select column_name from information_schema.columns
--    where table_schema = 'public' and table_name = 'user_sticker_packs'
--      and column_name = 'sort_order';                                   -- 1 صف
--   -- مستخدم عادي: select/insert/delete على صفوفه هو بس
--   -- anon: كل الأوامر مرفوضة (revoke فوق)

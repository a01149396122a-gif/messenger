-- patch_140_stickers_reorder_ROLLBACK.sql
-- تراجع patch_148_stickers_reorder.sql.
--
-- بيشيل reorder_pack_stickers ويرجّع sticker_edit_capabilities لنسخة
-- patch_140 (من غير مفتاح reorder). ترتيب الملصقات اللي اتغيّر فعلًا بيفضل
-- مكانه: `position` عمود عادي، والتراجع مش بيلغيه.

begin;

drop function if exists public.set_sticker_emojis(uuid, text);

drop function if exists public.reorder_pack_stickers(uuid, uuid[]);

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

-- التحقق بعد التراجع:
--   select public.reorder_pack_stickers('<pack>'::uuid, '{}'::uuid[]);
--   -- المتوقع: ERROR: function does not exist
--   select public.sticker_edit_capabilities();
--   -- المتوقع: {"add_to_pack": ..., "edit_sticker": ...} من غير reorder
--   select public.set_sticker_emojis('<sticker>'::uuid, '');
--   -- المتوقع: ERROR: function does not exist

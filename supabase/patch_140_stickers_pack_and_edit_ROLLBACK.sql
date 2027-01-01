-- patch_140_stickers_pack_and_edit_ROLLBACK.sql
-- تراجع patch_140_stickers_pack_and_edit.sql.
--
-- بيشيل: sticker_edit_capabilities()، add_sticker_to_pack(uuid, uuid)،
-- سياسة stickers_update_own، ومنح update (emojis, position)، ويرجّع
-- `unique (path)` على public.stickers.
--
-- تحذير مقصود: رجوع `unique (path)` مش ممكن لو فيه ملصقات اتضافت لحزم
-- تانية (نفس المسار في أكتر من صف). التراجع في الحالة دي **بيفشل بصوت
-- عالي** بدل ما يمسح صفوف المستخدم: الصفوف دي ملصقات حقيقية في حزم
-- حقيقية، ومسحها قرار بياخده صاحب الريبو مش سكربت تراجع.
-- لو عايز ترجع فعلًا وفيه تكرار، شيل الصفوف الزيادة الأول:
--   select path, count(*) from public.stickers group by path having count(*) > 1;
-- وبعدين شغّل الملف تاني.

begin;

drop function if exists public.sticker_edit_capabilities();

drop function if exists public.add_sticker_to_pack(uuid, uuid);

drop policy if exists stickers_update_own on public.stickers;

revoke update (emojis, position) on public.stickers from authenticated;

-- القيد المركّب بيتشال، وقيد path القديم بيرجع لو مفيش تكرار.
alter table public.stickers
  drop constraint if exists stickers_pack_id_path_key;

do $$
declare
  v_dups int;
begin
  select count(*) into v_dups
    from (
      select 1
        from public.stickers
       group by path
      having count(*) > 1
    ) d;

  if v_dups > 0 then
    raise exception
      'مش ممكن نرجّع unique(path): فيه % مسار متكرر في public.stickers. شيل الصفوف الزيادة الأول.', v_dups
      using errcode = 'P0001';
  end if;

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
       ) = array['path']
  ) then
    alter table public.stickers
      add constraint stickers_path_key unique (path);
  end if;
end;
$$;

commit;

-- التحقق بعد التراجع:
--   select public.sticker_edit_capabilities();   -- ERROR: function does not exist
--   select public.add_sticker_to_pack('...'::uuid, '...'::uuid); -- نفس الحاجة
--   select conname, pg_get_constraintdef(oid) from pg_constraint
--    where conrelid = 'public.stickers'::regclass and contype = 'u';
--   -- المتوقع: stickers_path_key | UNIQUE (path)
--   update public.stickers set emojis = '' where true;  -- المتوقع: permission denied

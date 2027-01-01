-- ============================================================
-- patch_132 — المدة الافتراضية للرسايل المختفية
-- ============================================================
-- المشكلة: مدة الاختفاء كانت بتتظبط جوه كل محادثة لوحدها، ومفيش إعداد
-- عام. واتساب فيه «الرسائل المختفية الافتراضية» في الخصوصية، وبتتطبق
-- على أي محادثة جديدة.
--
-- الحل: عمود على privacy_settings + تريجر على إنشاء المحادثة بياخد مدة
-- صاحب المحادثة الافتراضية لو المحادثة اتعملت من غير مدة.
-- المحادثات الموجودة مابتتأثرش (التريجر على insert بس).
-- ============================================================

begin;

alter table public.privacy_settings
  add column if not exists default_disappearing_seconds integer not null default 0;

alter table public.privacy_settings
  drop constraint if exists privacy_default_disappearing_values;
alter table public.privacy_settings
  add constraint privacy_default_disappearing_values
  check (default_disappearing_seconds in (0, 86400, 604800, 7776000));

create or replace function public.tg_chat_default_disappearing()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  -- المحادثة اتعملت بمدة صريحة؟ بنسيبها. غير كده بناخد الافتراضي بتاع
  -- صاحب المحادثة (اللي أنشأها).
  if coalesce(new.disappearing_seconds, 0) = 0 then
    select ps.default_disappearing_seconds
      into new.disappearing_seconds
      from public.privacy_settings ps
     where ps.user_id = new.created_by;
    new.disappearing_seconds := coalesce(new.disappearing_seconds, 0);
  end if;
  return new;
end;
$$;

drop trigger if exists chats_default_disappearing on public.chats;
create trigger chats_default_disappearing
  before insert on public.chats
  for each row execute function public.tg_chat_default_disappearing();

commit;

-- التحقق بعد التطبيق:
--   select column_name, column_default from information_schema.columns
--    where table_name = 'privacy_settings'
--      and column_name = 'default_disappearing_seconds';   -- 0
--   -- جرّب: حط 86400 لصفك، اعمل محادثة جديدة، وشوف disappearing_seconds = 86400

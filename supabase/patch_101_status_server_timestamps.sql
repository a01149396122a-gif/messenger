-- patch_101_status_server_timestamps.sql
-- وقت إنشاء الحالة ووقت انتهائها بيتحددوا على السيرفر، مش من العميل.
--
-- المشكلة: الجدول `statuses` بيدي `insert` على مستوى الجدول للمستخدمين
-- المسجلين، و`created_at`/`expires_at` ليهم قيم افتراضية بس مش مقفولين.
-- القيد `statuses_ttl` بيتحقق من العلاقة بين العمودين بس
-- (`expires_at > created_at` و`expires_at <= created_at + 25 hours`)،
-- فطلب واحد فيه
--   created_at = '2099-01-01', expires_at = '2099-01-02'
-- بيعدّي القيد، و«حالة ٢٤ ساعة» تبقى حالة دائمة: RLS بيخليها ظاهرة لأي حد
-- عنده شات مشترك، والتنظيف مش بيمسحها لأنها مش منتهية.
--
-- الحل: تريجر BEFORE INSERT بيضبط القيمتين من `now()` بتاع السيرفر، وأي
-- قيمة جاية من العميل بتتجاهل. التطبيق مش بيبعت العمودين أصلًا، فمفيش
-- تغيير في السلوك العادي.
--
-- آمن لإعادة التطبيق.

begin;

create or replace function public.tg_statuses_server_timestamps()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  new.created_at := now();
  new.expires_at := now() + interval '24 hours';
  return new;
end;
$$;

revoke execute on function public.tg_statuses_server_timestamps()
  from public, anon, authenticated;

drop trigger if exists statuses_server_timestamps on public.statuses;
create trigger statuses_server_timestamps
  before insert on public.statuses
  for each row execute function public.tg_statuses_server_timestamps();

commit;

-- التحقق بعد التطبيق:
--   -- محاولة إنشاء حالة بتاريخ مستقبلي: لازم ترجع بتاريخ النهارده
--   insert into public.statuses (user_id, kind, text_content, background_color,
--                               created_at, expires_at)
--     values (auth.uid(), 'text', 'اختبار', 4278255360,
--             '2099-01-01', '2099-01-02')
--     returning created_at, expires_at;
--   -- المتوقع: created_at ≈ now() و expires_at ≈ now() + 24h

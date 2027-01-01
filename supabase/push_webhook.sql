-- ============================================================
--  ربط الإشعارات بالداتابيز (Database Webhook)
--
--  الهدف: مفيش حد يقدر يبعت إشعار من غير رسالة حقيقية متخزنة.
--  التريجر بيرد على INSERT في messages، وبينادي Edge Function من السيرفر.
--  التطبيق نفسه مش بينادي حاجة.
--
--  الطريق المستحسن: ريليه صغير على سيرفرك (مجلد relay/) — أبسط في التشغيل
--  ومش بيتحسب على حدود Supabase. الدالة (functions/push) بتفضل كخطة بديلة.
--
--  الخطوات لو اخترت Edge Function:
--   1) انشر الدالة:   supabase functions deploy push --no-verify-jwt
--   2) حدّد السر:     supabase secrets set PUSH_WEBHOOK_SECRET=اكتب-سر-طويل-هنا
--   3) عدّل السطرين تحت (URL والسر) وشغّل الملف ده في SQL Editor
-- ============================================================

create schema if not exists private;

create table if not exists private.push_config (
  id     boolean primary key default true,
  url    text not null,
  secret text not null,
  -- مفتاح anon/publishable — لازم لو الهدف Edge Function، واختياري للريليه
  apikey text,
  constraint push_config_single_row check (id),
  -- سر قصير أو placeholder = مفيش إشعارات (أحسن من سر ضعيف)
  constraint push_config_secret_len check (char_length(secret) >= 24)
);

-- محدش من التطبيق يقدر يقرأ الجدول ده
alter table private.push_config enable row level security;
revoke all on private.push_config from anon, authenticated;

create extension if not exists pg_net;

create or replace function public.tg_push_on_message()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  cfg private.push_config;
begin
  -- الرسائل المحذوفة مش بتبعث إشعار
  if new.deleted_at is not null then
    return new;
  end if;

  select * into cfg from private.push_config where id;

  -- لو الإعدادات لسه placeholders أو ناقصة، منبعتش حاجة ونكمّل عادي
  if cfg.url is null
     or cfg.url = ''
     or position('PUT_PROJECT_REF' in cfg.url) > 0
     or cfg.secret is null
     or char_length(cfg.secret) < 24
     or position('PUT_' in cfg.secret) = 1 then
    return new;
  end if;

  -- ملاحظة مهمة: لو الهدف Edge Function، لازم header اسمه apikey
  -- (بقيمة anon key) وإلا الطلب بيرجع 401 في صمت — أشهر سبب لفشل النمط ده.
  -- الإشعار تحسين، مش شرط. أي خطأ هنا (شبكة، صلاحية، جدول ناقص)
  -- بيتجاهل، عشان ما يمنعش حفظ الرسالة نفسها.
  begin
    perform net.http_post(
      url := cfg.url,
      headers := jsonb_strip_nulls(jsonb_build_object(
        'Content-Type', 'application/json',
        'x-webhook-secret', cfg.secret,
        'apikey', cfg.apikey,
        'Authorization', case when cfg.apikey is null then null else 'Bearer ' || cfg.apikey end
      )),
      -- بنبعت رقم الرسالة بس. السيرفر بيقرأ الصف بنفسه، فمفيش نص رسالة
      -- بيسافر على الشبكة ولا بيتكتب في أي لوج.
      body := jsonb_build_object(
        'type', tg_op,
        'table', tg_table_name,
        'message_id', new.id
      ),
      timeout_milliseconds := 10000
    );
  exception when others then
    -- بنسجّل الفشل في لوج Postgres بدل ما يختفي في صمت
    raise warning 'push trigger failed for message %: %', new.id, sqlerrm;
  end;

  return new;
end;
$$;

-- دالة تريجر: محدش ينفّذها من برّه
revoke execute on function public.tg_push_on_message() from public, anon, authenticated;

drop trigger if exists messages_push_webhook on public.messages;
create trigger messages_push_webhook
  after insert on public.messages
  for each row execute function public.tg_push_on_message();

-- ============================================================
--  عدّل القيمتين دول وشغّل السطر
-- ============================================================
-- للريليه على سيرفرك (apikey = null):
insert into private.push_config (id, url, secret, apikey)
values (
  true,
  'https://YOUR_SERVER/push',
  'PUT_WEBHOOK_SECRET_AT_LEAST_24_CHARS_LONG',
  null
)
on conflict (id) do update
  set url    = excluded.url,
      secret = excluded.secret,
      apikey = excluded.apikey;

-- لو رجعت لـ Edge Function بدل الريليه، بدّل السطرين دول:
--   url    = 'https://PUT_PROJECT_REF.functions.supabase.co/push'
--   apikey = 'PUT_SUPABASE_ANON_KEY'   ← من غيرها الطلب بيرجع 401

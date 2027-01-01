-- ============================================================
--  00_private_schema.sql
--
--  لازم يتشغّل قبل patch_001.
--  patch_001 فيه دالة tg_push_on_message بتعرّف متغير من نوع
--  private.push_config، فلو الـ schema مش موجود الدالة بتفشل بخطأ
--  3F000: schema "private" does not exist.
--
--  الملف ده بيعمل الـ schema والجدول بس. التريجر نفسه في
--  push_webhook.sql اللي بيتشغّل بعد ما تنشر دالة الإشعارات.
--  آمن يتشغّل أكتر من مرة.
-- ============================================================

create schema if not exists private;

create table if not exists private.push_config (
  id     boolean primary key default true,
  url    text not null,
  secret text not null,
  apikey text,
  constraint push_config_single_row check (id),
  constraint push_config_secret_len check (char_length(secret) >= 24)
);

alter table private.push_config enable row level security;
revoke all on private.push_config from anon, authenticated;

create extension if not exists pg_net;

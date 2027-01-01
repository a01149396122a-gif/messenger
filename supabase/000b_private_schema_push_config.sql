-- 000b_private_schema_push_config.sql
-- Applied to mgfjceiordojeptwtspy on 2026-12-19 at about 23:00 EET, immediately after
-- 000a_schema.sql and before patch_001_security.sql.
--
-- NOTE ON ORDER: patch_001 failed with `ERROR 3F000: schema "private" does not exist`
-- because it references private.push_config. This DDL is the block that was missing;
-- it was taken from the push_webhook.sql bundle. Without it the repo cannot be rebuilt
-- in order.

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

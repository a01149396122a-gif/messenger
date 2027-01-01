-- patch_014_revision_seq_grant.sql
-- Defect: messages.revision defaults to nextval('public.messages_revision_seq')
-- (added by patch_006_revision), but the sequence was never granted to authenticated,
-- so every client INSERT into public.messages failed with:
--   42501 permission denied for sequence messages_revision_seq
-- Fix: grant the minimum the default needs. USAGE lets nextval() run; no table data access.

grant usage on sequence public.messages_revision_seq to authenticated;

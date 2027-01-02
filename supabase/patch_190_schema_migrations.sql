-- ============================================================
-- patch_190_schema_migrations.sql
-- DATE:       2026-12-31
-- STATUS:     APPLIED to production 2026-12-31 by agent (final state)
-- TOUCHES:    public.schema_migrations (new table) + 145 backfill rows
-- ROLLBACK:   drop table if exists public.schema_migrations;
-- ============================================================
--
-- سجل الباتشات المطبقة. الغرض: السؤال «إيه اللي نازل على القاعدة فعلًا»
-- يبقى استعلام واحد بدل مطابقة كل الكائنات في ١٤٤ ملف باتش — وهو اللي كشف
-- إن patch_106 (وصف المجموعة) وpatch_183 (بلاغ التسليم) كانوا ناقصين
-- والكود بيعتمد عليهم.
--
-- من هنا ورايح: أي باتش يتنفّذ يكتب سطره في نفس الـtransaction:
--   insert into public.schema_migrations(version, note)
--   values ('patch_NNN_name', 'applied YYYY-MM-DD by agent')
--   on conflict (version) do nothing;
--
-- قراءة عمود note:
--   • 'applied 2026-12-31 by agent' — نُفّذ واتأكد منه بالاختبار.
--   • 'verified 2026-12-31 live: …' — اتأكد من الكائن الحيّ بنفس اليوم.
--   • 'marker-verified backfill 2026-12-31' — كل كائنات الملف موجودة.
--
-- **مش في الجدول، ومقصود** (يعني «مش نازل»):
--   patch_062_read_receipts     — كود ميت، مفيش أي عميل بينادي الدالتين
--   patch_182_delivery_on_push  — دالة مكتوبة ومش مستخدمة (patch_183 بيغطيها)
--
-- ملاحظة على patch_091: نُفّذت **نسخة موجّهة** — revoke على الأربع `tg_*` (منهم `allow_new_signup`).
-- الملف الأصلي بيلغي الصلاحية عن كل حاجة ما عدا `username_available`، وده
-- هيكسر `app_update_feed` اللي `tool/verify_update_feed.sh` بيناديها بالـanon key.
-- ============================================================

begin;

create table if not exists public.schema_migrations (
  version    text primary key,
  applied_at timestamptz not null default now(),
  note       text
);
alter table public.schema_migrations enable row level security;
revoke all on public.schema_migrations from anon, authenticated;
comment on table public.schema_migrations is 'سجل الباتشات المطبقة على القاعدة. أي باتش يتنفّذ لازم يكتب سطره هنا.';

insert into public.schema_migrations(version, note) values
('patch_001_security','marker-verified backfill 2026-12-31'),
('patch_002_hardening','marker-verified backfill 2026-12-31'),
('patch_003_features','marker-verified backfill 2026-12-31'),
('patch_004_guards','marker-verified backfill 2026-12-31'),
('patch_006_revision','marker-verified backfill 2026-12-31'),
('patch_007_typing_voice','marker-verified backfill 2026-12-31'),
('patch_008_invites','marker-verified backfill; index invite_redemptions_code_idx missing'),
('patch_009_mute_pin','marker-verified backfill 2026-12-31'),
('patch_010_invite_fixes','marker-verified backfill 2026-12-31'),
('patch_011_contacts','marker-verified backfill 2026-12-31'),
('patch_012_contacts_cap_order','marker-verified backfill 2026-12-31'),
('patch_013_clear_and_star','marker-verified backfill 2026-12-31'),
('patch_014_revision_seq_grant','verified 2026-12-31 live: authenticated has USAGE on messages_revision_seq'),
('patch_015_reactions','marker-verified backfill 2026-12-31'),
('patch_016_signup_errors','marker-verified backfill 2026-12-31'),
('patch_017_realtime_send_guard','marker-verified backfill 2026-12-31'),
('patch_018_realtime_message_trigger','marker-verified backfill 2026-12-31'),
('patch_019_phone_hash_pepper','marker-verified backfill 2026-12-31'),
('patch_020_invite_wall','marker-verified backfill 2026-12-31'),
('patch_021_soft_delete_and_preview','marker-verified backfill 2026-12-31'),
('patch_022_chat_media_hardening','marker-verified backfill 2026-12-31'),
('patch_023_stickers','marker-verified backfill 2026-12-31'),
('patch_024_wallpapers','marker-verified backfill 2026-12-31'),
('patch_031_delete_account','verified 2026-12-31 live: messages_sender_id_fkey + chats_created_by_fkey = ON DELETE SET NULL'),
('patch_031b_delete_account_guards','marker-verified backfill 2026-12-31'),
('patch_031c_search_and_account_rate','marker-verified backfill 2026-12-31'),
('patch_031d_search_messages_live','marker-verified backfill 2026-12-31'),
('patch_032_user_channel_broadcast','marker-verified backfill 2026-12-31'),
('patch_033_pinned_messages','marker-verified backfill 2026-12-31'),
('patch_034_reaction_broadcast','marker-verified backfill 2026-12-31'),
('patch_035_link_previews','marker-verified backfill 2026-12-31'),
('patch_036_link_previews_lockdown','verified 2026-12-31 live (RLS on, no policies, grants revoked)'),
('patch_037_statuses','marker-verified backfill 2026-12-31'),
('patch_039_message_payload_broadcast','marker-verified backfill 2026-12-31'),
('patch_040_send_typing','marker-verified backfill 2026-12-31'),
('patch_042_cleanup_orphan_media_scope','marker-verified backfill 2026-12-31'),
('patch_043_realtime_user_channel_only','marker-verified backfill 2026-12-31'),
('patch_044_profiles_no_client_insert','marker-verified backfill 2026-12-31'),
('patch_045_profiles_column_reads','marker-verified backfill 2026-12-31'),
('patch_046_match_contacts_rate_limit','marker-verified backfill 2026-12-31'),
('patch_060_privacy_settings','marker-verified backfill 2026-12-31'),
('patch_061_profile_field_reads','marker-verified backfill 2026-12-31'),
('patch_061_profile_photos','verified 2026-12-31 live: profiles+chats in supabase_realtime, profiles_avatar_path_check exists'),
('patch_063_receipts_default_on','marker-verified backfill 2026-12-31'),
('patch_063_status_privacy','marker-verified backfill 2026-12-31'),
('patch_063b_receipts_gate','marker-verified backfill 2026-12-31'),
('patch_079_voice_calls','marker-verified backfill 2026-12-31'),
('patch_080_status_mutes','marker-verified backfill 2026-12-31'),
('patch_081_call_stale_sweep','marker-verified backfill 2026-12-31'),
('patch_082_username_change','marker-verified backfill 2026-12-31'),
('patch_083_inline_reply_capability','marker-verified backfill 2026-12-31'),
('patch_083_media_storage_accounts','marker-verified backfill 2026-12-31'),
('patch_083_pinned_presence_and_status_media','marker-verified backfill 2026-12-31'),
('patch_084_always_push_trigger','marker-verified backfill 2026-12-31'),
('patch_084_b2_usage_cron','verified 2026-12-31 live: cron b2-usage@23 4 * * * active, private.sweep_b2_usage exists'),
('patch_084_media_limits_150mb','verified 2026-12-31 live: chat-media file_size_limit=157286400'),
('patch_085_delivery_receipts','marker-verified backfill 2026-12-31'),
('patch_085_media_versions_sweep_cron','verified 2026-12-31 live: cron b2-versions-sweep@35 4 * * * active, private.sweep_b2_versions exists'),
('patch_085_perf_indexes','marker-verified backfill 2026-12-31'),
('patch_085_push_dispatch_inline','marker-verified backfill 2026-12-31'),
('patch_086_disappearing_messages','marker-verified backfill 2026-12-31'),
('patch_086_rls_initplan_and_outbox_cap','marker-verified backfill 2026-12-31'),
('patch_087_phone_discovery_hmac_and_limits','marker-verified backfill 2026-12-31'),
('patch_088_forwarded_media_read','marker-verified backfill 2026-12-31'),
('patch_089_rls_initplan','applied 2026-12-21; drift fixed 2026-12-31 by agent: 5 newer policies wrapped in (select auth.uid())'),
('patch_090_function_search_path','verified 2026-12-31 live: ar_norm, tg_call_session_touch, phone_mac all have proconfig'),
('patch_091_security_definer_execute','applied 2026-12-31 targeted: revoked anon EXECUTE on 4 tg_* (incl. allow_new_signup); app_update_feed left callable on purpose'),
('patch_092_profiles_public_invoker','marker-verified backfill 2026-12-31'),
('patch_093_chat_media_mime_allowlist','verified 2026-12-31 live: chat-media has 16 allowed mime types'),
('patch_094_realtime_private_topics','marker-verified backfill 2026-12-31'),
('patch_095_device_identity','marker-verified backfill 2026-12-31'),
('patch_096_call_signal_payload_broadcast','marker-verified backfill 2026-12-31'),
('patch_097_touch_last_seen_throttle','marker-verified backfill 2026-12-31'),
('patch_098_telemetry_retention','verified 2026-12-31 live: cron telemetry-retention@47 4 * * * active, private.purge_old_telemetry exists'),
('patch_099_realtime_topic_fn','marker-verified backfill 2026-12-31'),
('patch_100_my_session_count','marker-verified backfill 2026-12-31'),
('patch_100_status_media_auth','marker-verified backfill 2026-12-31'),
('patch_101_status_server_timestamps','marker-verified backfill 2026-12-31'),
('patch_102_statuses_realtime','verified 2026-12-31 live: statuses in supabase_realtime'),
('patch_103_privacy_settings_realtime','applied 2026-12-31 by agent: privacy_settings added to supabase_realtime'),
('patch_104_archive','marker-verified backfill 2026-12-31'),
('patch_105_search_in_chat','marker-verified backfill 2026-12-31'),
('patch_106_group_description','applied 2026-12-31 by agent (patch_106)'),
('patch_107_group_system_messages','marker-verified backfill 2026-12-31'),
('patch_108_search_messages_fast','marker-verified backfill 2026-12-31'),
('patch_109_presence_and_list_flags','marker-verified backfill 2026-12-31'),
('patch_111_message_mentions','marker-verified backfill 2026-12-31'),
('patch_112_search_chat_title','marker-verified backfill 2026-12-31'),
('patch_113_call_ring_ack','verified 2026-12-31 live: call_signals_kind_check includes ringing'),
('patch_114_media_set_object_bytes','marker-verified backfill 2026-12-31'),
('patch_115_reserve_slot_lock_order','marker-verified backfill 2026-12-31'),
('patch_116_message_rate_limit_errcode','marker-verified backfill 2026-12-31'),
('patch_117_message_media_path_guard','marker-verified backfill 2026-12-31'),
('patch_118_forwarded_media_retention','marker-verified backfill 2026-12-31'),
('patch_119_presence_last_seen_privacy','marker-verified backfill 2026-12-31'),
('patch_120_search_respects_expiry','marker-verified backfill 2026-12-31'),
('patch_121_media_reserve_slot_same_path','marker-verified backfill 2026-12-31'),
('patch_122_message_rate_limit_live_sync','marker-verified backfill 2026-12-31'),
('patch_123_sticker_pack_remove','marker-verified backfill 2026-12-31'),
('patch_124_sticker_favorites','marker-verified backfill 2026-12-31'),
('patch_125_messages_media_path_index','marker-verified backfill 2026-12-31'),
('patch_126_reaction_untoggle','marker-verified backfill 2026-12-31'),
('patch_127_reaction_rate_limit_sync','marker-verified backfill 2026-12-31'),
('patch_128_remote_config_admin','marker-verified backfill 2026-12-31'),
('patch_130_disappearing_90_days','marker-verified backfill 2026-12-31'),
('patch_131_content_reports','marker-verified backfill 2026-12-31'),
('patch_131_search_short_query','marker-verified backfill 2026-12-31'),
('patch_132_default_disappearing','marker-verified backfill 2026-12-31'),
('patch_133_linked_devices','marker-verified backfill 2026-12-31'),
('patch_134_kept_messages_survive_expiry','verified 2026-12-31 live: private.purge_expired_messages skips message_stars'),
('patch_135_privacy_groups_add','marker-verified backfill 2026-12-31'),
('patch_136_report_review','marker-verified backfill 2026-12-31'),
('patch_137_group_send_permission','marker-verified backfill 2026-12-31'),
('patch_138_privacy_default_disappearing_grant','verified 2026-12-31 live: authenticated has column UPDATE on privacy_settings.default_disappearing_seconds'),
('patch_139_report_media','marker-verified backfill 2026-12-31'),
('patch_140_stickers_pack_and_edit','marker-verified backfill 2026-12-31'),
('patch_141_admin_console','marker-verified backfill 2026-12-31'),
('patch_142_chat_invites','marker-verified backfill 2026-12-31'),
('patch_143_group_add_permission','marker-verified backfill 2026-12-31'),
('patch_144_transfer_ownership','marker-verified backfill 2026-12-31'),
('patch_145_delete_group','marker-verified backfill 2026-12-31'),
('patch_146_admin_chat_viewer','marker-verified backfill 2026-12-31'),
('patch_147_account_enforcement','marker-verified backfill 2026-12-31'),
('patch_148_stickers_reorder','marker-verified backfill 2026-12-31'),
('patch_149_owner_only_and_delete','marker-verified backfill 2026-12-31'),
('patch_150_staff_media_read','marker-verified backfill 2026-12-31'),
('patch_151_clear_chat_policy','marker-verified backfill 2026-12-31'),
('patch_152_last_message_type','marker-verified backfill 2026-12-31'),
('patch_153_message_hides','marker-verified backfill 2026-12-31'),
('patch_154_edit_and_delete_rpcs','marker-verified backfill 2026-12-31'),
('patch_155_mark_chat_read','marker-verified backfill 2026-12-31'),
('patch_160_saved_chat','marker-verified backfill 2026-12-31'),
('patch_161_delete_window_media','marker-verified backfill 2026-12-31'),
('patch_171_chat_changed_broadcast','marker-verified backfill 2026-12-31'),
('patch_172_polls','marker-verified backfill 2026-12-31'),
('patch_173_business_accounts','marker-verified backfill 2026-12-31'),
('patch_174_push_dispatch_reliability','marker-verified backfill 2026-12-31'),
('patch_180_call_direct_only','marker-verified backfill 2026-12-31'),
('patch_181_outbox_cron','marker-verified backfill 2026-12-31'),
('patch_183_delivery_on_outbox','applied 2026-12-31 by agent (patch_183)'),
('patch_184_business_profiles_anon','applied 2026-12-31 by agent: policy scoped to authenticated, anon revoked'),
('patch_185_status_duration_90s','applied 2026-12-31 by agent (patch_185)'),
('patch_187_member_removed_signal','applied 2026-12-31 by agent (patch_187)'),
('patch_188_saved_flag','applied 2026-12-31 by agent (patch_188)'),
('patch_188_saved_backfill','applied 2026-12-31 by agent (patch_188 backfill, 23 rows)')
on conflict (version) do nothing;

commit;

# Settings: staging and release order

These files are unshipped. The SQL fixture checks behavior on disposable PostgreSQL, with Auth and Realtime stubs. It does not prove live PostgREST, Storage, CDN, notification, or Android behavior.

- `060` creates settings and explicit saved contacts. A direct chat alone does not make someone a contact. New and existing profiles default to `everyone` for profile photos; blocking and the invite gate still apply. This is the additive step: it does not by itself enforce privacy on older readers. Do not expose enabled switches to users with only this step installed.
- `061` adds the masked profile RPC, masks directory fields and removes client grants for raw profile fields. **Do not apply independently in production.** Old app builds select all columns from `profiles` and can fail at sign-in once those grants are removed. The sibling profile-photo migration must also gate object storage before users can rely on photo privacy. Do not put previously public photo links into the new path; a previously issued signed link can keep working until it expires.
- `062` preserves owner unread counts separately, blocks shared read updates when disabled, and masks old receipts in `chat_list` and the direct API. Review exact deployed triggers, view definition, publication tables, grants and membership policies against this patch. Realtime must never publish the private cursor relation, which also has no client grants.
- `063` narrows the existing Story audience and preserves the existing shared-chat eligibility. Verify current Story REST/RPC and object reads all use the authorization helper, including any out-of-Supabase media edge path.

## Stage first

1. Apply `060` to staging with the current schema. Verify signup, invite/onboarding, profile access, old and new chat navigation.
2. Have the build owner ship a compatibility build in staging: no client `profiles.select('*')`; lookup by `profiles_public`, use safe explicit columns for the signed-in user's own profile, then use the masked RPC once the SQL is ready. Hide the new server settings until the server privacy and photo paths are enabled together. Do not fall back to reading raw private fields under the new behavior.
3. Have the database owner compare live `pg_get_viewdef`/`pg_get_functiondef`, grants, RLS and Realtime publication membership with the staged definitions. Preserve auth and chat filters, existing public view columns, and existing read behavior when receipts are on. Review the photo owner's Storage rules and all existing media access routes. Run `privacy_check.sql` and exercise with staged test accounts: owner, explicitly saved contact, shared chat only, blocked pair, stranger, uninvited and signed-out. Validate both REST and Realtime, group and direct unread badges, and actual photo/status object reads.
4. If supported old releases still use wildcard profile selects, keep production unchanged pending the owner's decision. One path is a reviewed compatibility release and upgrade window (or required update only with explicit approval). A no-forced-update alternative needs a separately designed private backing table plus a sanitized compatibility API, coordinated with the presence/notification worker and photo owner; do not blindly replace the live `profiles` table with a view.
5. Once the compatibility path is accepted and verified, deploy the finalized post-060 SQL and photo enforcement together. Enable the new settings only after testing denial as a non-owner. No app release, migration, account deletion, or live data changes were performed from this branch.

## Platform limits

- No new Flutter plugins. The app's local notification preferences affect app-generated alerts, and the device setting controls alerts presented by Android when the app is closed. Closed-app message notifications already use generic content; no Firebase/relay protocol change in this patch.
- Automatic attachment image previews are controlled by Wi-Fi, mobile or roaming on Android. Inline video/voice downloads remain manual; existing sticker downloads are unchanged. On a platform where the network kind cannot be established, a restricted setting leaves previews manual. Network usage here counts downloaded media through the app's cache, not the device's total or the user's carrier bill.
- Default chat wallpaper is local and does not overwrite custom per-chat wallpapers. Text scale affects chat navigation routes and retains the device's accessibility scale. Account deletion opens the app's existing confirmation screen.

Development tests: `flutter test` and `python3 tools/test_settings_postgres.py` after installing development-only `pgserver` and `psycopg2-binary`.

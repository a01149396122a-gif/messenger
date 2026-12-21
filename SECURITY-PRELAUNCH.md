# Pre-launch security review — live state, 2026-12-21

Project `mgfjceiordojeptwtspy` (eu-west-1), repo `a01149396122a-gif/messenger` @ `main` (10dd972).
Everything below was read from the live project (SQL editor + dashboard), not from the patch files.
Nothing in the database has been changed by this review; the patches in this branch are not applied.

## 1. Tables without RLS — none

```
select relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relkind='r' and not c.relrowsecurity;
```
→ 0 rows. No materialized/foreign/partitioned tables in `public` either.

Also checked: `anon` has no SELECT/INSERT/UPDATE/DELETE grant on any `public` table
(only REFERENCES/TRIGGER/TRUNCATE on call_sessions, call_signals, profiles_public), and a
publishable-key REST call to call_sessions/call_signals/messages/profiles/chats returns
`42501 permission denied`.

Ten `public` tables have RLS on with no policy (deny-all for clients, server-only):
activity_pings, allowed_emails, b2_usage, media_deletion_queue, media_storage_accounts,
media_storage_objects, notification_outbox, push_sent, turn_config, upload_sessions. Correct as is.

## 2. Call tables — already participant-scoped, no `using(true)`

Live `pg_policies` for call_sessions / call_signals (5 policies):

| policy | cmd | expression |
|---|---|---|
| call_sessions_select | SELECT | is_chat_member(chat_id) AND (caller_id = auth.uid() OR callee_id = auth.uid()) |
| call_sessions_insert | INSERT | caller_id = auth.uid() AND is_chat_member(chat_id) AND callee is a member |
| call_sessions_update | UPDATE | caller_id = auth.uid() OR callee_id = auth.uid() |
| call_signals_select | SELECT | is_call_participant(call_id) |
| call_signals_insert | INSERT | from_user = auth.uid() AND is_call_participant(call_id) AND call still ringing/accepted |

No policy on either table uses `true`. SDP/ICE in `call_signals.payload` is readable only by the
caller and callee; nobody else can read it or inject candidates into someone else's call.
The two `using (true)` SELECT policies that do exist are `app_config.app_config_read` and
`link_previews.link_previews_read` (public read of app config and link metadata) — both look intended.

## 3. Realtime Authorization — needs one setting + one code change

Live `realtime.messages` policies: `chat_members_can_receive` (broadcast, is_chat_member(topic)),
`user_channel_read` (broadcast, topic = user:<uid>), `chat_members_can_broadcast_typing` (insert,
typing only). All `to authenticated`; no anon policy. Private channels are authorized correctly.

Live Realtime setting: **"Allow public access to channels" = ON**. That switch is what lets any
client with the anon key subscribe to a channel with no RLS check at all.

Two subscriptions in the app are public today (`lib/data/supabase_chat_repository.dart:370`
`avatars`, `:1482` `reactions:$chatId`, both `onPostgresChanges`), so turning the switch off as-is
would stop avatar and reaction live updates. Fix in the same change: make both channels
`RealtimeChannelConfig(private: true)` and add the matching `realtime.messages` SELECT policies.

Postgres Changes and DELETE: `reactions:$chatId` subscribes with `PostgresChangeEvent.all`.
Postgres Changes does not apply RLS to DELETE, so a subscriber receives delete rows for every
chat, not just their own. The chat channel already broadcasts reaction changes from a trigger
(patch_034), so the cleanest fix is to drop that `onPostgresChanges` subscription and rely on the
existing broadcast.

## 4. Media bucket — private already, but the MIME allowlist is gone

Live `storage.buckets`: chat-media `public=false`, status-media `public=false`, stickers `public=false`.
Reads go through `createSignedUrl(path, 900)` (15 minutes) in `media_cache.dart` / `media_storage.dart`.
No public URL is ever handed out, so "anyone with the path can open it" does not hold.

What is wrong: chat-media has `allowed_mime_types = null` and `file_size_limit = 157286400`.
patch_022 set a 10 MB limit with an allowlist; a later video change cleared the allowlist, so any
content type (html, svg, js) can be uploaded. `patch_093` restores the allowlist and keeps 150 MB.

Storage policies (13, all `to authenticated`): read is membership-bound per chat folder,
insert is `<chat_id>/<uid>/...` with write permission, delete is uploader-only. status-media and
stickers are scoped the same way. No anon policy.

## 5. Secrets in git history — one real leak

gitleaks 8.28.0 over all 817 commits, 12 findings:

- **`android/key.properties` — storePassword and keyPassword in clear text (commit 5a0028b,
  2026-12-21) and still tracked in HEAD.** The upload keystore `android/app/upload-keystore.jks`
  was committed in c3ae35d and deleted in dca9d6b, so both the keystore and its passwords are in
  history. Anyone with read access to this repo can sign an APK that updates the installed app.
- Firebase/GCP API keys (`android/app/google-services.json`, `lib/firebase_options.dart`): these
  are public-by-design Firebase keys; restrict them by package name + SHA-1 in Google Cloud rather
  than rotating.
- `lib/supabase_config.dart`: the publishable key. Public by design.
- The other seven hits are SharedPreferences key names (`battery_exemption_prompt_v1`,
  `notified_msgs_v1`) — false positives.

Action: stop tracking `android/key.properties`, read the signing values from CI secrets, and treat
the keystore password as known. The keystore itself cannot be replaced without breaking updates for
anyone who already installed the app.

## 6. Security Advisor

Live: 1 error, 69 warnings, 15 suggestions.

- Error — Security Definer View `public.profiles_public`. `patch_092` recreates it with
  `security_invoker = true`. Same columns, same filter; `profiles_select` already lets any allowed
  user read profiles, and `authenticated` has column-level SELECT on the five columns, so results
  are unchanged.
- Warning 0011 (function_search_path_mutable) — 3: `public.ar_norm`, `public.tg_call_session_touch`,
  `private.phone_mac`. `patch_090` sets `search_path = public, pg_temp`.
- Warning 0002 (auth_rls_initplan) — 48 policies call `auth.uid()` directly. `patch_089` rewrites
  them mechanically to `(select auth.uid())`; nothing else in the expression changes.
- Warning (anon can execute SECURITY DEFINER) — 4: `tg_broadcast_pin`, `tg_broadcast_typing`,
  `tg_call_set_duration`, `private.tg_status_active_limit`. `patch_091` revokes EXECUTE from
  public/anon/authenticated. `username_available` stays callable (signup uses it).
- Extensions in public (`pg_net`, `pg_trgm`) — moving them changes every reference; left alone.
- RLS-enabled-no-policy on the ten server tables above — intended.

No view reads `auth.users` (checked through `pg_depend`), so there is nothing to switch to
`security_invoker` there.

## 7. Auth settings before opening signup (live values)

| setting | now | wanted |
|---|---|---|
| Allow new users to sign up | ON | ON |
| Confirm email | **OFF** | ON |
| Email OTP expiration | 3600 s | 3600 s ✔ |
| Email OTP length | 8 | 8 ✔ |
| Allow anonymous sign-ins | off | off ✔ |
| CAPTCHA (Turnstile) | **disabled** | Cloudflare Turnstile |
| Leaked-password protection | **off** | on |
| Secure password change | off | optional |
| Password min length | 6 | 8 recommended |
| Phone provider | disabled | — (no test phone numbers can be in use) |

Turning "Confirm email" on changes signup for everyone: existing users with unconfirmed emails will
not be able to sign in until they confirm. Confirm the blast radius (count in `auth.users` where
`email_confirmed_at is null`) before flipping it.

## Order of application

1. `patch_089`, `patch_090`, `patch_091`, `patch_092`, `patch_093` — each in its own transaction,
   each with the before/after query below.
2. Code: private channels + drop the reaction Postgres Changes subscription.
3. Realtime: "Allow public access to channels" → OFF (only after step 2 ships).
4. Auth: Confirm email ON, Turnstile on, leaked-password protection on.
5. Repo: untrack `android/key.properties`.

## Before/after proof (run as postgres in the SQL editor)

```sql
-- 0002
select count(*) from pg_policies where schemaname='public'
 and (coalesce(qual,'')||coalesce(with_check,'')) ~ 'auth\.(uid|role|jwt|email)\(\)'
 and (coalesce(qual,'')||coalesce(with_check,'')) !~ '\(select auth\.';
-- 0011
select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.prokind='f'
   and not exists (select 1 from unnest(coalesce(p.proconfig,'{}'::text[])) c where c like 'search_path=%')
   and not exists (select 1 from pg_depend d where d.objid=p.oid and d.deptype='e');
-- anon-executable definer functions
select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where p.prosecdef and n.nspname in ('public','private')
   and has_function_privilege('anon',p.oid,'EXECUTE') and p.proname <> 'username_available';
-- definer views
select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='public' and c.relkind='v'
   and coalesce(array_to_string(c.reloptions,','),'') not like '%security_invoker=true%';
```

Functional check that the policies still behave the same, as a real signed-in user:

```sql
begin;
select set_config('request.jwt.claims',
  json_build_object('sub','<a real user uuid>','role','authenticated')::text, true);
set local role authenticated;
select count(*) from messages;            -- same number before and after
select count(*) from chat_list;
select count(*) from profiles_public;
rollback;
```

## 8. The code change that goes with the Realtime switch

`lib/data/supabase_chat_repository.dart`

- line ~370 `_db.channel('avatars')` → add `opts: const RealtimeChannelConfig(private: true)`.
- line ~1482 `_db.channel('reactions:$chatId')` → same, **and** delete the `onPostgresChanges`
  block on `message_reactions`: Postgres Changes does not apply RLS to DELETE, so every subscriber
  receives delete rows for every chat. The chat channel already receives reaction changes from the
  trigger broadcast (patch_034), so nothing is lost.

`supabase/patch_094_realtime_private_topics.sql` adds the two `realtime.messages` SELECT policies
those private topics need. Ship the patch and the code together, then turn
"Allow public access to channels" off.

## 9. Applied 2026-12-21 (live project mgfjceiordojeptwtspy)

All five patches were applied from the SQL editor, each in its own transaction, then verified.

| check | before | after |
|---|---|---|
| 0002 auth_rls_initplan policies | 48 | **0** |
| 0011 function_search_path_mutable (public) | 2 | **0** |
| anon-executable SECURITY DEFINER functions | 4 | **0** |
| security-definer views | 1 | **0** |
| chat-media allowed_mime_types | null (any type) | **16 types** |
| chat-media file_size_limit | 157286400 | 157286400 (unchanged, as instructed) |

Functional check as a signed-in user (claims set + `set local role authenticated`, then rollback):
`messages 212, chat_list 9, profiles_public 34, call_sessions 35, message_reactions 6` — RLS still
returns the same rows, no permission errors.

Note on 089: the first pass wrapped `auth.uid()` inside deparsed text that already contained
`( SELECT auth.uid() AS uid)`, which produced nested selects. A second pass normalised every
expression back to a single `( SELECT auth.uid() AS uid)`; the verification query is case-insensitive
and reports 0 unwrapped and 0 nested. `supabase/patch_089_rls_initplan.sql` now carries the normalising version.

### Confirm email: keep it OFF, and why

Password-reset mail currently lands in spam through the project's SMTP, so requiring email
confirmation would lock new users out of their own accounts. Do not turn "Confirm email" on until
email delivery is fixed and proven (delivered to inbox, not spam, from the real sending domain).
This is a decision by the app owner, not an oversight.

### CAPTCHA (Turnstile): not enabled yet, on purpose

Enabling CAPTCHA in Supabase Auth makes the auth endpoints require a captcha token on signup and
sign-in. The Flutter client does not send one, so flipping the switch alone would break sign-in for
every user. It needs the client change first (`signIn`/`signUp`/`resetPasswordForEmail` taking a
`captchaToken` from a Turnstile widget), then the server switch. The Turnstile site key goes in the
app config and the secret key in the Supabase Auth settings.

## 10. android/key.properties untracked

`android/key.properties` was tracked even though `.gitignore` already listed it, so the keystore
passwords sat in HEAD. Removed from tracking on this branch (the local file stays for local builds).
The CI workflows already build it from secrets, so nothing else changes. Secrets CI needs:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`.
The keystore password should still be treated as known and replaced at the next keystore rotation;
the keystore file itself cannot change without breaking updates for installed users.

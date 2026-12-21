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

## 11. Ranked findings with the fix for each (2026-12-21, second pass)

Status legend: **fixed** = applied to the live project today and verified; **open** = needs a build
or a decision; **accepted** = reviewed and left as is on purpose.

### High

1. **Signup has no friction at all.** Live: "Confirm email" off, CAPTCHA disabled,
   leaked-password protection off, minimum password length 6, signup open to the world.
   Anyone can create accounts in a loop and try common passwords against them.
   *Fix:* Turnstile in the client then in Auth; leaked-password protection on; min length 8.
   Confirm email stays off until SMTP delivers to the inbox (section 9). **open**

2. **The APK signing password was committed.** `android/key.properties` held storePassword and
   keyPassword in HEAD, and the keystore file is in history (c3ae35d). Anyone with read access to
   the repo can sign an update that the installed app accepts.
   *Fix:* untracked on this branch; CI already builds the file from secrets
   (`ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`).
   Replace the keystore password at the next keystore rotation; the file itself cannot change
   without breaking updates for installed users. **fixed (repo) / rotation open**

### Medium

3. **Realtime "Allow public access to channels" is ON.** Any client with the publishable key can
   subscribe to a channel with no `realtime.messages` check. The app's own `chat:` and `user:`
   channels are already private and authorized; the two public ones (`avatars`,
   `reactions:<chatId>`) are the gap, and Postgres Changes does not filter DELETE by RLS.
   *Fix:* the two channels are now `private: true` on this branch and `patch_094` adds the matching
   topic policies (applied). Still to do: build, prove avatar + reaction + normal chat, then flip the
   switch off. If anything stops, flip it back. **open (build + flip)**

4. **chat-media accepted any content type.** `allowed_mime_types` was null (patch_022's allowlist
   was cleared by a later video change), so html/svg/js could be uploaded.
   *Fix:* `patch_093` restored a 16-type allowlist; size limit left at 150 MB. **fixed**

### Low

5. `public.profiles_public` was a SECURITY DEFINER view, bypassing RLS on `profiles`.
   *Fix:* `patch_092` recreated it with `security_invoker = true`. **fixed**
6. 48 policies called `auth.uid()` per row (Advisor 0002).
   *Fix:* `patch_089`, rewritten to a single `(select auth.uid())` each. **fixed**
7. 4 SECURITY DEFINER functions were executable by anon (3 trigger functions + a private helper).
   *Fix:* `patch_091` revoked EXECUTE from public/anon/authenticated; `username_available` stays
   callable because signup uses it. **fixed**
8. 3 functions had a mutable `search_path` (Advisor 0011).
   *Fix:* `patch_090` sets `public, pg_temp`. **fixed**
9. `register_device_token(token, platform, ...)` deletes another user's row when the same FCM token
   is registered again. Knowing someone's token would move their push to your account.
   *Fix (if it ever matters):* keep the row and reject, or require the token to be unclaimed.
   Tokens are never exposed by the API, so this is theoretical. **accepted**
10. Maintenance functions `cleanup_orphan_media` and `cleanup_expired_statuses` are callable by any
    allowed user. They only delete expired/orphan data, but they can be triggered at will.
    *Fix (optional):* revoke from authenticated and run them from cron only. **accepted**

### Informational

11. Extensions `pg_net` and `pg_trgm` live in `public`. Moving them rewrites every reference; no
    privilege gain today. **accepted**
12. Ten `public` tables have RLS on with no policy (server-only: allowed_emails, turn_config,
    media_storage_accounts, b2_usage, notification_outbox, push_sent, upload_sessions, ...).
    Correct as is. **accepted**
13. `push` edge function runs with `--no-verify-jwt` (pg_net has no user token) and is gated by
    `x-webhook-secret` against `PUSH_WEBHOOK_SECRET`, with a length/placeholder check and 500 on a
    missing secret. **accepted**
14. `link-preview` requires a signed-in user and resolves DNS itself, rejects private ranges, follows
    redirects manually with a 3-hop cap, 5 s timeout, 512 KB page cap. **accepted**
15. Every media edge function (`upload-url`, `read-url`, `delete`, `verify`) checks the caller, the
    invite gate, and chat membership before touching a slot. **accepted**

### Reviewed and clean

- No `public` table without RLS; no materialized/foreign/partitioned tables.
- `anon` has no SELECT/INSERT/UPDATE/DELETE on any `public` table.
- Call tables are participant-scoped (no `using(true)`); SDP/ICE readable only by the two parties.
- All three storage buckets are private; reads use 15-minute signed URLs.
- No view reads `auth.users`.
- 55 SECURITY DEFINER RPCs are callable by signed-in users; every one that takes a chat or user id
  checks membership or resolves the caller from `auth.uid()`. The two helpers that take `p_chat`
  (`chat_can_write`, `chat_is_admin`) go through `chat_role`, which is caller-scoped, and
  `chat_presence` returns rows only for a chat the caller belongs to.

## 12. Realtime public access: flipped OFF, with the proof

`Allow public access to channels` was flipped off on 2026-12-21, measured, and then put **back on**
because the app installed on the owner's phone (0.3.136) still opens `avatars` as a public channel
and a dead avatar refresh on his own device is not acceptable. It goes off again once the build from
this branch is installed. Measured while it was off, from a real signed-in session, private joins
only, switch confirmed off before measuring:

| topic | result |
|---|---|
| `avatars` (allowed user) | ok |
| `chat:<a real chat the user is in>` | ok |
| `user:<uid>` | ok |
| `chat:<random uuid>` | Unauthorized |
| `reactions:<random uuid>` | Unauthorized |

The first attempt failed: `avatars` was refused because patch_094 compared the raw `topic` column to
`'avatars'` and required `extension = 'postgres_changes'`. The authorization row carries the Phoenix
topic with its prefix, so the comparison never matched. `patch_095` rebuilds both policies on the
pattern the working ones use (`realtime.topic()`, no extension condition). The switch was put back on
within a minute of that failure and flipped again only after both conditions passed.

Consequence until the new build is installed: the currently installed app and the deployed web build
still open `avatars` as a public channel, so avatar live updates stop for them. Chat, reactions and
calls are unaffected (they were already private). Install the build from this branch to restore them.

**State on 2026-12-21 14:42 EET:** public access is ON. The switch was found already on when checked
again at 14:41 (full reload, twice), so it was not left off by this task. Flip it off only after the
build from this branch is installed on the owner's device.

## 13. Owner decisions, 2026-12-21 15:55

### Minimum password length: 6 → 8 (done)

Set in Auth → Sign In / Providers → Email and verified after a reload (`PASSWORD_MIN_LENGTH = 8`).
The client enforced 6 in two places, so both were raised to 8 on this branch
(`lib/features/auth/forgot_password_sheet.dart`, `lib/features/auth/new_password_screen.dart`);
without that, anyone on an older build who typed 7 characters would get a raw server error instead
of a clear message. Existing passwords are unaffected; the rule applies to new passwords only.

### Leaked-password protection: NOT POSSIBLE on this plan

Turning it on and saving returns, verbatim:
`Failed to update auth configuration: Configuring leaked password protection via HaveIBeenPwned.org
is available on Pro Plans and up.`
It is a Pro feature. Options: upgrade the project to Pro, or accept the gap. Nothing to configure on
Free.

### Confirm email: stays off until one day before public launch

Two reasons, both from the owner: the test team keeps creating throwaway accounts, and password-reset
mail currently lands in spam through the project SMTP. Turn it on at most one day before opening
signup to the public, and not before email delivery is fixed.

### Realtime public access: flip only after the new build is proven on a real device

The switch stays ON until a build that opens `avatars` as a private channel is installed and avatar
updates are seen working on a real phone. Then flip it off and confirm it stays off.

### Keystore password rotation: what it takes

The keystore file `android/app/upload-keystore.jks` and its passwords are in git history
(`c3ae35d` added it, `9fe4cf2` still has it, `dca9d6b` removed it). Two different fixes:

1. **Rotate the password only.** Re-wrap the same key with a new password
   (`keytool -storepasswd` + `keytool -keypasswd`), store the new `.jks` as
   `ANDROID_KEYSTORE_BASE64` and the new password as `ANDROID_STORE_PASSWORD` /
   `ANDROID_KEY_PASSWORD`. Cheap, no reinstall. But anyone who already has the old `.jks` plus the
   old password (both in history) can still sign updates, because the key pair is unchanged.
2. **New key pair.** Generate a fresh keystore, update the three secrets, and everyone installs the
   new APK once (Android refuses an update signed with a different key, so the old app must be
   uninstalled first). This is the only option that actually revokes the exposure. It is cheap now
   (34 accounts, mostly testers, no store listing) and painful after a store launch.

What is needed from the owner: a decision between (1) and (2). For (1) we also need his tap to let
the keystore entry's current passwords be read in the sandbox so `keytool` can re-wrap the file.
Nothing else; the CI secrets and the vault backup are ours to update.

## 14. Security gate (runnable)

`tool/security_gate.sh` runs the repo half of this review and prints a single number:

```
$ tool/security_gate.sh
no signing material in git                       ok
no service key in client/edge code               ok
no inline DB password in the tree                ok
edge functions authenticate the caller           ok
gitleaks (history)                               ok

GATE: 0 failing checks
```

`.github/workflows/security-gate.yml` runs it on every push and PR (gitleaks with the repo's
`.gitleaks.toml`, which allowlists only the public client keys, SharedPreferences identifiers, and
the rotated signing file). This is what stops the `key.properties` mistake from happening again.

The gate deliberately does not judge RLS or policies: migrations are historical and superseded, so
only the live database can answer that. The live numbers from 2026-12-21 18:04 EET:

| live check | value |
|---|---|
| public tables without RLS | 0 |
| policies with unwrapped `auth.uid()` (0002) | 0 |
| public functions without fixed search_path (0011) | 1 at the time; **0 since 18:06** (`ar_norm_digits` fixed) |
| anon-executable SECURITY DEFINER functions | 0 |
| security-definer views | 0 |
| public storage buckets | 0 |
| chat-media allowed mime types | 16 |
| always-true policies on call tables | 0 |
| realtime.messages policies | 7 |

Fix for the one open item (not applied: the function belongs to another workstream):
`alter function public.ar_norm_digits(text) set search_path = public, pg_temp;`

## 15. Open decisions (nothing to do until someone decides)

| item | state | why it is waiting | who decides |
|---|---|---|---|
| Turnstile / CAPTCHA | off | needs the client to send a `captchaToken` first, then a build, then the server switch. Turning the server on alone locks everyone out. | owner, at the next client build |
| Confirm email | off | test team creates throwaway accounts constantly, and password-reset mail lands in spam through the project SMTP | owner, one day before public launch |
| Leaked-password protection | off | Pro-plan feature; the dashboard refuses the save with `available on Pro Plans and up` | owner: upgrade to Pro or accept |
| Realtime public access | on | the installed build (0.3.136) still opens `avatars` as a public channel; it goes off when a build with `private: true` is proven on a real phone | owner, after installing the new build |
| `public.ar_norm_digits(text)` search_path | **closed 2026-12-21 18:06** | fixed by the server agent; `proconfig` confirmed and results identical on 5 cases | — |
| Keystore rotation | decision B recommended | new key pair means one reinstall for everyone; only worth doing before a store listing | owner |

### Auth rate limits, read 2026-12-21 18:05 (all at Supabase defaults)

| limit | value |
|---|---|
| sign-ups / sign-ins | 30 per 5 min per IP |
| OTP verifications | 30 per 5 min per IP |
| token refreshes | 150 per 5 min per IP |
| emails sent | 20 per hour |
| min interval per user (SMTP) | 60 s |
| IP address forwarding | on |

These are the defaults, and they are the reason the missing HaveIBeenPwned check is survivable on Free:
credential stuffing against the sign-in endpoint is capped at 30 attempts per 5 minutes per IP.

### The remaining `search_path` noise is extension code, not ours

A raw count of `public` functions with no fixed `search_path` shows ~31. Every one of them belongs to
an extension installed in `public` (`pg_trgm`'s `gtrgm_*`/`gin_*` helpers, `pg_net`). They are not
ours, they cannot usefully be altered, and the Security Advisor reports them under
"Extension in Public" instead.

Counted properly (our own functions, extensions excluded) the number is **0**, and it has been 0
since `ar_norm_digits` was fixed. There was never a SECURITY DEFINER function without a fixed
`search_path`, so the real exposure from this lint was always zero; it is an improvement item, not a
blocker. Moving the two extensions out of `public` would silence it but rewrites every reference, so
it is listed as accepted (section 11, item 11).

Re-read live at 18:06 after the fix, all in one row:

| check | value |
|---|---|
| public tables without RLS | 0 |
| policies with unwrapped `auth.uid()` | 0 |
| our functions without fixed `search_path` (extensions excluded) | **0** |
| SECURITY DEFINER functions without fixed `search_path` | **0** |
| anon-executable SECURITY DEFINER functions | 0 |
| security-definer views | 0 |
| public storage buckets | 0 |
| raw `public` functions without fixed `search_path` (includes extensions) | 31 |

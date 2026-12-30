# WhatsApp Android resource spec (com.whatsapp 2.26.49.1)

Extracted measurements, colours and animation curves from the official WhatsApp Android APK, for matching the Android look/behaviour in Flutter. **Values only. No WhatsApp assets, images or drawables are shipped or reproduced.**

## Source and verification

| Field | Value |
|---|---|
| App | WhatsApp Messenger (WhatsApp LLC) |
| package | `com.whatsapp` (read from `AndroidManifest.xml` inside the APK) |
| versionName | `2.26.49.1` |
| versionCode | `264900110` |
| APK size | 119,372,545 bytes |
| MD5 | `be76577b5a75dbad293292dac600b148` |
| Download source | Aptoide pool (`gamesandapps0` store), md5 matched the published one |
| Signing cert | `C=US, ST=California, L=Santa Clara, O=WhatsApp Inc., OU=Engineering, CN=Brian Acton` |
| Signature scheme | v1 + v2 + v3 + v3.1 all **verified** by `apksigner verify` (see `raw/apksigner_verify.txt`) |
| Signer cert (Android 13+, v3.1) | `CN=WhatsApp LLC, O=WhatsApp LLC, L=Menlo Park, ST=California, C=US`, RSA 4096 |
| Signer cert SHA-256 | `fb920d381bee1b2093f27dc8f13d994da629dc91887d0529b35c9a2dc4f4a6c2` |
| Legacy signer (API 24-32) | `CN=Brian Acton, OU=Engineering, O=WhatsApp Inc., L=Santa Clara, ST=California, C=US`, DSA 1024 |
| Legacy cert SHA-256 | `3987d043d10aefaf5a8710b3671418fe57e0e19b653c9df82558feb5ffce5d44` |

Verification (`apksigner verify --verbose --print-certs`, build-tools 34): **Verifies** — v1 true, v2 true, v3 true, v3.1 true, one signer lineage with a valid rotation proof (WhatsApp LLC cert for Android 13+, the older WhatsApp Inc. cert for API 24-32). That proves the file was signed by the holder of those keys and has not been modified after signing. It does not by itself prove the certificate belongs to WhatsApp; that rests on the certificate identity and on the version/hash matching other listings. File date in the APK: 2026-12-04.

Independent corroboration of the certificate (not from the file itself):
- The /e/OS community write-up on APK signature verification quotes exactly these two `com.whatsapp` certificates and both SHA-256 digests (WhatsApp LLC v3.1 signer, Brian Acton legacy signer): https://community.e.foundation/t/howto-verify-apk-signatures-and-reflect-on-publisher-trust/30719
- AAPKs lists v2.26.49.1 (264900110) with MD5 `be76577b5a75dbad293292dac600b148` - the same MD5 as this file - signed with the `8B:0D:EB:F9...` certificate: https://aapks.com/apk/whatsapp-messenger/version/
- niceapk lists the same two certificate digests for Google Play builds of `com.whatsapp`: https://niceapk.com/whatsapp/

## The one hard limitation: resource names are removed

WhatsApp's release build strips resource names. Of 70,030 resources, 57,393 have no name at all (`dimen/(name removed)`, `color/(name removed)`, `layout/(name removed)`). **Nothing in this spec is guessed from a name.** Every value is keyed by its resource id (`0x7f07xxxx` = dimen, `0x7f06xxxx` = color, `0x7f0exxxx` = layout, `0x7f08xxxx` = drawable).

What still carries names, and is therefore usable as evidence:

- **View ids** (19,714, all named): `bubble_bg`, `conversation_row_*`, `composer_input_row`, `input_attach_button`, `sticker_*`, `fab`, `contact_row_*`, … Layouts are identified by the view ids they contain.
- Material/AndroidX **interpolators** (`fast_out_slow_in`, `m3_sys_motion_easing_*`) and a few library arrays.
- `id`, `attr` (app attrs, partially) and framework attributes (resolved with the API-34 `android.R$attr` table).

## Files

| File | What |
|---|---|
| `dimens.json` | 5,164 dimen entries. Each: `resource_id`, `name` (always null = removed), `raw_key`, `default_value`, `unit`, and `configs` (every qualifier variant: `sw600dp`, `land`, `h720dp`, `night`, locale…). 396 of them are aliases; `alias_chain` shows the reference path to the final value. |
| `colors.json` | 2,511 colour entries: `default` (values/), `night` (values-night) and `other_configs` separated. Hex is `#AARRGGBB`. Entries whose value is a `(file)` are ColorStateList XMLs, not flat colours. |
| `animations.json` | All 101 `anim/`, 27 `animator/` and 19 `interpolator/` resources, decoded: durations (ms), start offsets, from/to values, and interpolator definitions (`pathData` / control points). |
| `layouts.json` | Decoded trees of the layouts identified by named view ids: composer, conversation screen, toolbar, conversation list, contact row, sticker panel, attach picker row, FAB, attach button, and the six layouts that contain `bubble_bg`. Each attribute is resolved to its value with the resource id and type. |
| `flutter_mapping.md` | Component-by-component table with Flutter equivalents. |
| `raw/resources_table_dump.txt` | `aapt2 dump resources` output (full table, 70,030 entries, all configs). |
| `raw/arsc_parsed_raw.json` | `resources.arsc` parsed to `resource_id -> {type, key, config -> (dataType, data)}`. |
| `raw/id_names.txt` | All named view ids. |
| `raw/xmltree_layouts/` | Raw `aapt2 dump xmltree` dumps of the key layouts. |
| `raw/apk/WhatsApp-2.26.49.1.apk` | The verified APK itself (for further extraction). |
| `raw/*.py` | The extractor: `arsc.py` (resources.arsc parser), `axml.py` (binary XML decoder), `extract.py`/`gen*.py` (value resolution + JSON build). |

## How it was extracted

1. `aapt2 dump resources` (build-tools 2.20) for the full table.
2. Own `resources.arsc` parser for exact config variants and reference resolution (aapt2 prints aliases as `@dimen/(name removed)`, losing the target id).
3. Own binary-XML decoder for layouts/animations, with framework attribute names from the API-34 `android.R$attr` constant table.

**Cross-check:** my parsed values were compared against aapt2 for all 5,159 dimen defaults and 1,059 hex colour defaults: 0 mismatches. (aapt2 prints negative dimens as unsigned, e.g. `16777213dp`; the runtime value is `-3dp`, which is what this spec stores.)

## How far the style chain got

Layouts reference theme attributes (`?0x7f0401b9`, `?0x7f04096f`) rather than direct colour resources; the theme is selected at runtime per screen, so those colours are not statically resolvable from `resources.arsc`. One concrete chain was traced (toolbar text style `0x7f1505ed`, 39 attributes) and produced only two real values. Component typography and most dark-mode colours therefore need the theme-to-screen mapping, not just the resource table.

## Not possible from the APK

- Resource names (removed, see above).
- Which dimen belongs to which widget, beyond the layouts that can be identified by their named view ids. Unclassified values stay unclassified here on purpose.
- Runtime-computed values (code-side paddings, Compose dimensions in `dp` literals inside DEX) — these are not in the resource table. They would need smali/APK analysis of the code, a separate job.

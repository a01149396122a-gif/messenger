# Design tokens: how to change how this app looks

This app is a Flutter messenger (Arabic, RTL). Everything visual is defined in one
place and every screen reads from it. You can change colours, type, spacing,
radii, shadows, animation timing, backgrounds and branding without touching a
single screen file.

Read this file, make your change in the files listed below, run the checks at the
bottom, and stop. Nothing else needs to be edited.

---

## 1. Where the look lives

| File | What it owns | Open it when |
| --- | --- | --- |
| `lib/theme/design_tokens.dart` | The token layer: `Space` (spacing), `Radii` (corner radii), `Sizes` (icons, avatars, borders), `AppColors` (semantic colours), `AppTypography` (type scale), `AppShadows`, `AppMotion` (durations + curves), and the `context.*` accessors. | You need a new value, or you are changing spacing, radii, type, motion or a semantic colour role. |
| `lib/theme/app_theme.dart` | The palettes: `emeraldLight`, `emeraldDark`, `oceanLight`, `oceanDark`, and `activePreset` (which palette is live). Builds `ThemeData`. | You are changing an actual colour value, or adding a palette. |
| `lib/theme/chat_colors.dart` | Chat-only palette: chat canvas, incoming/outgoing bubble, ticks, quote blocks, reactions. | Changing anything inside the conversation screen. |
| `lib/theme/status_tokens.dart` | Status module palette, derived from `AppColors` (so it follows the preset). | Changing status screens only. |
| `lib/design/app_design.dart` | `AppDesign` presets (branding + palette + type + spacing + radii + shadows + sizes + motion + image quality), `activeDesign`, `appStatusBackgrounds`, `appWallpaperPresetsLight/Dark`, `AppLogo`. | Changing app name/logo, wallpaper presets, status backgrounds, or adding a whole preset. |

Screens live in `lib/features/`, data and network in `lib/data/`, shared widgets
in `lib/widgets/`. **You never need to edit those to change the look.**

## 2. The one rule

No visual value is written inside a screen. Screens read tokens:

```dart
// correct
padding: const EdgeInsets.all(Space.u16),
borderRadius: BorderRadius.circular(Radii.r16),
color: context.colors.primary,
style: context.texts.titleMedium,
duration: context.motion.normal,
curve: context.motion.standardCurve,
```

```dart
// wrong - the lint test fails on these
padding: const EdgeInsets.all(16),
borderRadius: BorderRadius.circular(16),
color: const Color(0xFF006B58),
color: Colors.green,
fontSize: 14,
duration: const Duration(milliseconds: 200),
curve: Curves.easeInOut,
```

`test/design_lint_test.dart` enforces this. It scans every file under `lib/`
except `lib/theme/` and `lib/design/` and fails on: `Color(0x…)`, `Colors.*`,
`fontSize:` with a number, `Curves.*`, `Duration(milliseconds|seconds: N)`,
numbers inside `EdgeInsets.*` / `SizedBox(height|width:)`, `Radius.circular(N)`
and `BoxShadow(blurRadius|spreadRadius: N)`.

If a value truly is not visual (a network timeout, a retry delay), put
`// design-lint: ok` at the end of the line and write why. That is the only
escape hatch.

## 3. What each token controls

### Colours (`AppColors`, in `lib/theme/app_theme.dart`)

One `AppColors` object per mode (light and dark). Roles, not shades:

| Token | Controls |
| --- | --- |
| `primary` / `onPrimary` | Accent: send button, selected states, links, FAB, active tab. |
| `surface` / `chatCanvas` / `card` / `border` | Screen background, chat background, cards/sheets, dividers and outlines. |
| `textPrimary` / `textSecondary` / `textDisabled` | Body text, captions, disabled labels. |
| `success` / `danger` / `warning` (+ `on…`) | Confirmations, destructive actions, alerts. |
| `bubbleIncomingBg` / `bubbleIncomingText` / `bubbleIncomingMeta` / `bubbleIncomingLink` | Incoming message bubble. |
| `bubbleOutgoingBg` / `bubbleOutgoingText` / `bubbleOutgoingMeta` / `bubbleOutgoingLink` | Outgoing message bubble. |
| `tickSent` / `tickDelivered` / `tickRead` | Message ticks. |
| `storyRingUnseen` / `storyRingSeen` / `storyRingCloseFriends` / `storyLiveBadge` | Status rings and live badge. |
| `unreadBadgeBg` / `unreadBadgeText` | Unread counters. |
| `skeletonBase` / `skeletonHighlight` | Loading placeholders. |
| `shadowColor` | Base for all elevation shadows. |
| `onMedia` / `mediaScrim*` / `onMediaSoft` / `onMediaBorder` / `onMediaDim` / `mediaCanvas` | Anything drawn over photos and video. |

Chat-specific colours (bubbles in the chat screen, quote blocks, reactions) are
in `lib/theme/chat_colors.dart` (`AppChatColors`); status colours in
`lib/theme/status_tokens.dart` (`StatusTokens`). Both are derived from
`AppColors`, so changing the palette changes them too.

### Type (`AppTypography`, `lib/theme/design_tokens.dart`)

`AppTypography.standard()` defines every text style: `displayTitle`,
`pageTitle`, `sectionHeader`, `chatTitle`, `body`, `bodyStrong`, `message`,
`subtitle`, `meta`, `badge`, `button`, `dialogTitle`, `listTitle`, `caption`,
`overline`. Each has size, weight, line height and letter spacing. Screens use
`context.texts.<style>` (Material `TextTheme`) or `context.typography.<style>`.

The app deliberately uses the system font: `test/no_custom_fonts_test.dart`
fails if a font family is hard-coded. To change the typeface, add the font in
`pubspec.yaml` (owner of the build), then set `fontFamily` once in
`AppTheme.build` - not per screen.

### Spacing (`Space`), radii (`Radii`), sizes (`Sizes`)

Const values in `lib/theme/design_tokens.dart`. They are const so they work
inside `const` widgets.

- `Space.uN` - every gap, padding, margin, and fixed block height. The scale is
  a 2pt grid: `u2 u4 u6 u8 u10 u12 u14 u16 u18 u20 u22 u24 u28 u32 u40 u48 u64
  u72 u88 u108 u120 u140`.
- `Radii.rN` - every corner: `r1_5 r2 r4 r6 r8 r10 r11 r12 r13 r16 r20 r22 r24
  r28 r32`, plus `Radii.pill` for circles.
- `Sizes.*` - icons (`iconXs…iconXxl`), `tickIcon`, `touchTargetMin`, avatars
  (`avatarSm/Md/Lg`), `listTileMinHeight`, `unreadBadgeMin`, `storyRingWidth`,
  `storyRingGap`, `dividerThickness`, `bubbleTailWidth/Height`,
  `messageMaxWidthFraction`, `borderWidth`, `ringSpread`, `textShadowBlur`,
  `textShadowOffset`.

Changing one value changes every screen that uses it.

### Shadows (`AppShadows`)

`AppShadows.fromColor(shadowColor, isDark:)` builds `none`, `card`, `floating`,
`bubble` from the palette's `shadowColor`. Read them with
`context.shadows.card` etc. Do not write a `BoxShadow` in a screen.

### Motion (`AppMotion`)

| Token | Value | Used for |
| --- | --- | --- |
| `fast` | 120 ms | taps, small fades, ripples |
| `normal` | 200 ms | page and sheet transitions, bubble animations |
| `slow` | 320 ms | larger movements, expanding panels |
| `skeleton` | 1200 ms | shimmer loop |
| `standardCurve` | `easeInOutCubic` | default curve |
| `emphasizedCurve` | `easeOutCubic` | entrances, send |
| `decelerateCurve` | `fastOutSlowIn` | settling motion |
| `storyText` / `storyImage` | 5 s / 7 s | how long a status stays on screen |

Screens read `context.motion.fast|normal|slow` and
`context.motion.standardCurve|emphasizedCurve|decelerateCurve`. Turning every
animation off in one place: set `motionEnabled: false` on the active
`AppDesign` (or use `AppMotion.disabled`).

### Backgrounds and wallpapers

Chat wallpapers are **data**, not painting code:

- The presets are `appWallpaperPresetsLight` and `appWallpaperPresetsDark` in
  `lib/design/app_design.dart` - plain `ChatWallpaper` values (`inherit`,
  `solid`, `gradient`, `doodle`, plus a user-picked local image).
- `lib/features/chat/chat_wallpaper_layer.dart` renders whatever value it is
  given: a solid colour, a gradient, a drawn doodle pattern, or a stored image.
- Status text backgrounds are `appStatusBackgrounds` in the same file.

To add a wallpaper: append one `ChatWallpaper` line to the light and/or dark
list. No widget changes.

## 4. Recipes

### Change the accent colour

1. Open `lib/theme/app_theme.dart`.
2. In `emeraldLight` and `emeraldDark` (and/or `oceanLight`/`oceanDark`), change
   `primary` (and `onPrimary` if the new accent needs light or dark text on it).
3. Run `flutter test test/theme/` - the contrast test fails if text on the new
   colour is below 4.5:1.

### Change a font size or weight

Open `AppTypography.standard()` in `lib/theme/design_tokens.dart` and edit the
style (e.g. `body`). Every screen using that style follows.

### Change how fast something animates

Open `AppMotion.base` in the same file and change `fast`, `normal` or `slow`.
To disable motion entirely, set `motionEnabled: false` on the preset in
`lib/design/app_design.dart`.

### Change spacing or corner roundness globally

`Space` and `Radii` in `lib/theme/design_tokens.dart`. Example: `u16 = 20`
makes every 16pt gap 20pt.

### Add a whole new look (palette)

1. Copy `emeraldLight`/`emeraldDark` in `lib/theme/app_theme.dart` to
   `violetLight`/`violetDark` and change the values.
2. Add the case to `AppTheme.build`.
3. Add `violet` to the `ThemePreset` enum and a matching entry in
   `appDesigns` in `lib/design/app_design.dart`.
4. Select it: `activePreset.value = ThemePreset.violet` (or from settings).

### Change the app name or logo

`appBranding` in `lib/design/app_design.dart`: `appName`, `tagline`, and either
`logoAsset: 'assets/branding/logo.png'` or a `logoIcon`.

## 5. What must never be touched

- `lib/features/**`, `lib/widgets/**` - screens and widgets. They must keep
  reading tokens; they are not where the look is defined.
- `lib/data/**` - network, database, storage, sync. Not visual.
- `pubspec.yaml`, `android/`, `web/`, `supabase/`, `relay/` - build and backend
  owned elsewhere. If you need a new asset file, ask the build owner to add it.
- `test/shots/*.png` and `test/audit/*.png` - reference screenshots. Regenerate
  them only after a deliberate visual change, with `--update-goldens`.

## 6. How to check your change

```bash
flutter analyze                                   # no new errors
flutter test test/design_lint_test.dart           # no visual value in a screen
flutter test test/theme/                          # every palette key + contrast
flutter test test/no_custom_fonts_test.dart       # no hard-coded font family
flutter test test/all_screens_shots_test.dart     # 52 screen renders still build
```

To see the change: `flutter test test/all_screens_shots_test.dart
--update-goldens` writes fresh PNGs to `test/shots/` (light and dark for every
screen). Look at `s_chats_light.png` and `s_chat_light.png` first - they show
the accent, bubbles, ticks and background.

## 7. What is not tokenised yet

- **Icon sizes** (`Icon(..., size: 20)`) are still literals in screens. The
  standard sizes exist as `Sizes.iconXs…iconXxl`; the rest are on the list.
- **Free-form widget dimensions** (`SizedBox(width: 140)`, custom container
  heights) are literals unless they use `Space` or `Sizes`. They are layout,
  not theme, but they will move to tokens next.
- **Per-screen one-off radii** (11, 13, 1.5) exist as tokens only because they
  already shipped that way; prefer `Radii.r12`/`r16` for new work.

Nothing else in the visual layer is hard-coded.

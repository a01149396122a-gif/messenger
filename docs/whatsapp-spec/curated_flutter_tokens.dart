// WhatsApp Android tokens — measured from the official APK.
// Source: com.whatsapp 2.26.49.1 (versionCode 264900110), signing cert WhatsApp Inc.
// Method: resources.arsc + layout binary XML. Every constant below is verified;
// nothing here is estimated. Each line names the layout/id and the resource id it came from.
//
// Resource names are stripped in WhatsApp's release build, so entries are identified
// by resource id. Values only — no WhatsApp assets or drawables are reproduced.
//
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

class WaTokens {
  const WaTokens._();

  // ───────────────────────── composer (input bar) ─────────────────────────
  // layout res/kgv.xml, id composer_input_row

  /// Input field min height. res/kgv.xml id/input_layout → dimen 0x7f07044d
  static const double composerInputMinHeight = 48;

  /// Send / mic / camera button box. res/kgv.xml ids send_btn, mic_button → dimen 0x7f0713b7
  static const double composerButtonSize = 48;

  /// Camera button box. res/kgv.xml id camera_btn → dimen 0x7f07044e
  static const double composerCameraButtonSize = 48;

  /// Horizontal margin around send/mic buttons. res/kgv.xml → dimen 0x7f070e2c (→ 0x7f070fe2)
  static const double composerButtonMarginHorizontal = 8;

  /// Vertical margin of the whole input row. res/kgv.xml id composer_input_row → dimen 0x7f070fe2
  static const double composerRowMarginVertical = 8;

  /// Vertical padding inside the text field. res/kgv.xml id/entry → dimen 0x7f070e21 (→ 0x7f070fe7)
  static const double composerEntryPaddingVertical = 4;

  /// End padding inside the text field. res/kgv.xml id/entry → dimen 0x7f070e20 (→ 0x7f070fe2)
  static const double composerEntryPaddingEnd = 8;

  /// Start padding of the input capsule. res/kgv.xml id/input_layout → dimen 0x7f070e25 (→ 0x7f070feb)
  static const double composerInputPaddingStart = 2;

  /// End padding of the input capsule. res/kgv.xml id/input_layout → dimen 0x7f070e24
  static const double composerInputPaddingEnd = 3;

  /// Start margin of the input capsule. res/kgv.xml id/input_layout → dimen 0x7f070e23 (→ 0x7f070fe2)
  static const double composerInputMarginStart = 8;

  /// Horizontal margin of composer banners. res/kgv.xml (question composer stubs) → dimen 0x7f07140e
  static const double composerBannerMarginHorizontal = 16;

  /// Input capsule corner radius. drawable 0x7f080d8b (shape) used as input_layout background → dimen 0x7f070fe9
  static const double composerInputRadius = 24;

  /// Input capsule fill. drawable 0x7f080d8b solid → color 0x7f060631 (→ 0x7f060903 / 0x7f0609d6)
  static const Color composerInputFill = Color(0x26C2BDB8);

  // ───────────────────────── message bubble ─────────────────────────

  /// Horizontal padding of the message text inside the bubble.
  /// res/h7k.xml id/message_content paddingStart → dimen 0x7f07048c (→ 0x7f070fe2)
  static const double bubbleContentPaddingStart = 8;

  /// res/h7k.xml id/message_content paddingEnd → dimen 0x7f070de1
  static const double bubbleContentPaddingEnd = 8;

  /// Top margin of message content. res/h7k.xml id/message_content → dimen 0x7f071410
  static const double bubbleContentMarginTop = 4;

  /// Space below each bubble in the list. res/if6.xml id/message_bubble_container → dimen 0x7f071410
  static const double bubbleSpacing = 4;

  /// Margin around a bubble wrapper. res/h2-.xml id/message_bubble_wrapper → dimen 0x7f071420
  static const double bubbleWrapperMargin = 8;

  /// Corner radius of the "event" bubble shape (not the text bubble).
  /// res/fcp.xml (drawable conversation_row_event_bubble_background) → dimen 0x7f070482
  static const double eventBubbleRadius = 8;

  // ───────────────────────── chat list row ─────────────────────────

  /// Row height. res/h-y.xml (contact row) → dimen 0x7f070507
  static const double chatRowHeight = 76;

  /// Subgroup photo stub in the chat row: height 56. res/h-y.xml
  /// id/subgroup_contact_photo → dimen 0x7f07034a. Width is 52 (dimen 0x7f07034b).
  ///
  /// NOT the row avatar: `contact_photo` has no fixed size (wrap_content) inside
  /// `contact_selector`, which is 80dp wide (16 + 48 + 16) — so the row avatar
  /// is 48dp (`Sizes.listAvatar`).
  static const double chatRowSubgroupPhotoHeight = 56;

  /// Subgroup photo stub width. res/h-y.xml → dimen 0x7f07034b
  static const double chatRowSubgroupPhotoWidth = 52;

  /// Small badge over the avatar. res/h-y.xml → dimen 0x7f0713e0
  static const double chatRowAvatarBadgeSize = 24;

  /// Trailing action button box. res/h-y.xml → dimen 0x7f0703a4
  static const double chatRowActionButtonSize = 48;

  // ───────────────────────── sticker panel ─────────────────────────

  /// Sticker tile height. res/k9r.xml (sticker item layout) → dimen 0x7f070672
  static const double stickerTileHeight = 88;

  /// Vertical margin between sticker tiles. res/k9r.xml → dimen 0x7f071419
  static const double stickerTileMarginVertical = 2;

  /// Container box inside a tile. res/k9r.xml id/stickerContainer → dimen 0x7f070670
  static const double stickerContainerSize = 78;

  /// The sticker image itself. res/k9r.xml id/sticker → dimen 0x7f07066e
  static const double stickerImageSize = 72;

  // ───────────────────────── motion ─────────────────────────

  /// Scale-in 0.9 → 1.0 (pivot 50% / 100%). res/o.xml <scale>
  static const Duration animScaleIn = Duration(milliseconds: 220);

  /// Alpha fade 0 → 1. res/o.xml <alpha>
  static const Duration animAlphaFast = Duration(milliseconds: 150);

  /// Alpha 1 → 0.8 pulsing, repeat reverse. res/y.xml <alpha>
  static const Duration animPulse = Duration(milliseconds: 700);

  /// Opacity animator used by material components. res/c0.xml, res/c1.xml <objectAnimator>
  static const Duration animatorOpacity = Duration(milliseconds: 200);

  /// res/gzg.xml (fast_out_slow_in) pathInterpolator
  static const Curve fastOutSlowIn = Cubic(0.4, 0, 0.2, 1);

  /// res/gy6.xml (m3_sys_motion_easing_standard) control points (0.2, 0, 0, 1)
  static const Curve m3Standard = Cubic(0.2, 0, 0, 1);

  /// res/gy7.xml (m3_sys_motion_easing_standard_accelerate) control points (0.3, 0, 1, 1)
  static const Curve m3StandardAccelerate = Cubic(0.3, 0, 1, 1);

  /// res/gy8.xml (m3_sys_motion_easing_standard_decelerate) control points (0, 0, 0, 1)
  static const Curve m3StandardDecelerate = Cubic(0, 0, 0, 1);

  /// res/gy3.xml (m3_sys_motion_easing_emphasized_accelerate) control points (0.3, 0, 0.8, 0.2)
  static const Curve m3EmphasizedAccelerate = Cubic(0.3, 0, 0.8, 0.2);

  /// res/gy4.xml (m3_sys_motion_easing_emphasized_decelerate) control points (0.1, 0.7, 0.1, 1)
  static const Curve m3EmphasizedDecelerate = Cubic(0.1, 0.7, 0.1, 1);

  /// res/gy5.xml (m3_sys_motion_easing_linear) control points (0, 0, 1, 1)
  static const Curve m3Linear = Cubic(0, 0, 1, 1);
}

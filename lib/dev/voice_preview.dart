// معاينة تطويرية: فقاعة الرسالة الصوتية الحقيقية على شاشة بمقاس تليفون.
//
// الغرض: رندر حقيقي (Flutter web) للفقاعة اللي بتشحن فعلًا، عشان نقارن
// الشكل بلقطة واتساب من غير ما نفتح التطبيق كله بحساب حقيقي.
//
// التشغيل:
//   flutter build web -t lib/dev/voice_preview.dart
//   python3 -m http.server -d build/web 8080
//   google-chrome --headless --screenshot=out.png --window-size=393,852 \
//     --force-device-scale-factor=2.75 http://localhost:8080
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../features/chat/chat_voice_bubble.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../theme/chat_colors.dart';
import '../theme/design_tokens.dart';

void main() => runApp(const VoicePreviewApp());

class VoicePreviewApp extends StatelessWidget {
  const VoicePreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(
        brightness: Brightness.dark,
        palette: AppPalette.waDark,
      ),
      builder: (BuildContext context, Widget? child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const VoicePreviewPage(),
    );
  }
}

class VoicePreviewPage extends StatelessWidget {
  const VoicePreviewPage({super.key});

  /// موجة زي اللي في تسجيل حقيقي: ٤٨ قيمة ٠..١٠٠.
  static const List<int> _wave = <int>[
    8, 12, 18, 10, 22, 34, 28, 16, 12, 20, 38, 52, 44, 26, 18, 30,
    46, 64, 58, 34, 20, 16, 28, 44, 56, 40, 24, 18, 14, 26, 42, 34,
    22, 16, 12, 24, 36, 28, 18, 14, 10, 18, 26, 20, 14, 10, 8, 6,
  ];

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    return Scaffold(
      backgroundColor: c.chatBackground,
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: <Widget>[
            const SizedBox(height: Space.u16),
            _label(context, '(أ) مرايا RTL — الصورة يمين والزرار شمال'),
            _row(
              context,
              seconds: 10,
              at: '٩:٤٩ ص',
              width: 296,
              withAvatar: true,
              mine: false,
            ),
            const SizedBox(height: Space.u14),
            _label(context, '(ب) حرفي زي لقطة واتساب — الصورة شمال والزرار يمين'),
            _row(
              context,
              seconds: 10,
              at: '٩:٤٩ ص',
              width: 296,
              withAvatar: true,
              mine: false,
              literal: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 12, bottom: 4),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Text(
            text,
            style: TextStyle(
              fontFamily: AppFonts.family,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.colors.textSecondary,
            ),
          ),
        ),
      );

  Widget _row(
    BuildContext context, {
    required int seconds,
    required String at,
    bool playing = false,
    Duration at5 = Duration.zero,
    double speed = 1,
    double? width,
    bool withAvatar = false,
    bool mine = true,
    bool literal = false,
  }) {
    final AppChatColors c = AppChatColors.of(context);
    final Color bubbleColor = mine ? c.outgoingBubble : c.incomingBubble;
    final TextStyle metaStyle = TextStyle(
      fontFamily: AppFonts.chatFamily,
      fontFamilyFallback: AppFonts.chatFallback,
      fontSize: ChatTypography.timeSize,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
      fontFeatures: const <FontFeature>[ChatTypography.tabular],
      color: mine ? c.outgoingTime : c.incomingTime,
    );

    final Widget bubble = Padding(
      padding: const EdgeInsetsDirectional.only(start: 12, end: 15),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          constraints: const BoxConstraints(
            maxWidth: 393 * Sizes.messageMaxWidthFraction,
          ),
          child: CustomPaint(
            painter: _BubbleFramePainter(
              color: bubbleColor,
              tailSide: 1,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 8,
                end: 4,
                top: 6.35,
                bottom: 6.35,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 5),
                child: SizedBox(
                  width: width,
                  child: ChatVoiceBubble(
                    avatar: withAvatar
                        ? VoiceSenderAvatar(
                            badgeColor: bubbleColor,
                            child: Container(
                              width: Sizes.voiceAvatarSize,
                              height: Sizes.voiceAvatarSize,
                              decoration: const BoxDecoration(
                                color: Color(0xFF1D5C8F),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person,
                                size: 24,
                                color: Color(0xFFBFD8EA),
                              ),
                            ),
                          )
                        : null,
                  path: 'preview/voice-$seconds.m4a',
                  waveform: _wave,
                  playing: playing,
                  playingPath: playing ? 'preview/voice-$seconds.m4a' : null,
                  position: ValueNotifier<Duration>(at5),
                  seconds: seconds,
                  total: Duration(seconds: seconds),
                  meta: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(at, style: metaStyle),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.schedule_rounded,
                        size: Sizes.tickIconState,
                        color: c.outgoingTime,
                      ),
                    ],
                  ),
                  style: metaStyle,
                  speed: speed,
                  playColor:
                      mine ? const Color(0xFFE9EDEF) : const Color(0xFF8696A0),
                  wavePlayed:
                      mine ? const Color(0xFFE9EDEF) : const Color(0xFF53BDEB),
                  wavePending:
                      mine ? const Color(0xFF4F8A7E) : const Color(0xFF667781),
                  onToggle: () {},
                  onSeek: (Duration _) {},
                  onCycleSpeed: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // (ب): نفس الفقاعة بالحرف باتجاه LTR زي لقطة واتساب.
    return literal
        ? Directionality(textDirection: TextDirection.ltr, child: bubble)
        : bubble;
  }
}

/// نسخة من رسّام فقاعة الشات (نفس الاستدارة واللون) عشان المعاينة تبان
/// زي الشاشة الحقيقية.
class _BubbleFramePainter extends CustomPainter {
  const _BubbleFramePainter({required this.color, this.tailSide = 0});

  final Color color;
  final int tailSide;

  static const double _tailRadius = 6;
  static const double _radius = Radii.bubble;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double r = math.min(_radius, h / 2);
    final Paint fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    final double t = math.min(_tailRadius, r);
    final Radius sharp = Radius.circular(t);
    final Radius soft = Radius.circular(r);
    final RRect rr = tailSide < 0
        ? RRect.fromLTRBAndCorners(
            0, 0, w, h,
            topLeft: sharp,
            topRight: soft,
            bottomLeft: soft,
            bottomRight: soft,
          )
        : tailSide > 0
            ? RRect.fromLTRBAndCorners(
                0, 0, w, h,
                topLeft: soft,
                topRight: sharp,
                bottomLeft: soft,
                bottomRight: soft,
              )
            : RRect.fromLTRBR(0, 0, w, h, soft);
    canvas.drawPath(Path()..addRRect(rr), fill);
  }

  @override
  bool shouldRepaint(_BubbleFramePainter old) =>
      old.color != color || old.tailSide != tailSide;
}

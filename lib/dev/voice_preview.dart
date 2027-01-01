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
  /// عيّنة حقيقية مستخرجة من تسجيل (preview_voice.wav) بنفس منطق
  /// WaveformEngine: بوابة -50..-5 dBFS وأس 0.72.
  static const List<int> _wave = <int>[95, 54, 54, 44, 44, 0, 0, 45, 45, 0, 18, 18, 46, 50, 50, 41, 55, 55, 37, 37, 0, 0, 54, 55, 55, 32, 46, 55, 55, 0, 0, 0, 0, 0, 0, 0, 59, 90, 91, 91, 54, 0, 0, 0, 82, 92, 92, 0];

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
            _label(context, 'واردة - سكون'),
            _row(
              context,
              seconds: 10,
              at: '٩:٤٩ ص',
              width: 296,
              withAvatar: true,
              mine: false,
            ),
            const SizedBox(height: Space.u14),
            _label(context, 'واردة - تشغيل ٢٥٪'),
            _row(
              context,
              seconds: 10,
              at: '٩:٤٩ ص',
              width: 296,
              withAvatar: true,
              mine: false,
              playing: true,
              at5: const Duration(milliseconds: 2500),
              speed: 1,
            ),
            const SizedBox(height: Space.u14),
            _label(context, 'واردة - تشغيل ٧٥٪ + سرعة ١.٥'),
            _row(
              context,
              seconds: 10,
              at: '٩:٤٩ ص',
              width: 296,
              withAvatar: true,
              mine: false,
              playing: true,
              at5: const Duration(milliseconds: 7500),
              speed: 1.5,
            ),
            const SizedBox(height: Space.u14),
            _label(context, 'صادرة - تشغيل'),
            _row(
              context,
              seconds: 10,
              at: '٩:٤٩ ص',
              width: 296,
              withAvatar: true,
              mine: true,
              playing: true,
              at5: const Duration(milliseconds: 5000),
              speed: 2,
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
            maxWidth: Layout.referenceWidth * Sizes.messageMaxWidthFraction,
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
                            badgeIconColor: const Color(0xFF53BDEB), // design-lint: ok (شاشة معاينة للمطوّرين: بتحاكي ألوان واتساب الحقيقية، مش مسار مستخدم)
                            child: Container(
                              width: Sizes.voiceAvatarSize,
                              height: Sizes.voiceAvatarSize,
                              decoration: const BoxDecoration(
                                color: Color(0xFF1D5C8F), // design-lint: ok (شاشة معاينة للمطوّرين: بتحاكي ألوان واتساب الحقيقية، مش مسار مستخدم)
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person,
                                size: Sizes.iconLg,
                                color: Color(0xFFBFD8EA), // design-lint: ok (شاشة معاينة للمطوّرين: بتحاكي ألوان واتساب الحقيقية، مش مسار مستخدم)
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
                      const SizedBox(width: Space.u4),
                      // علامة استلام مقروءة (✓✓) — مش ساعة الانتظار.
                      Icon(
                        Icons.done_all_rounded,
                        size: Sizes.tickIconState,
                        color: c.statusRead,
                      ),
                    ],
                  ),
                  style: metaStyle,
                  speed: speed,
                  playColor:
                      mine ? const Color(0xFFE9EDEF) : const Color(0xFF8696A0), // design-lint: ok (شاشة معاينة للمطوّرين: بتحاكي ألوان واتساب الحقيقية، مش مسار مستخدم)
                  wavePlayed:
                      mine ? const Color(0xFFE9EDEF) : const Color(0xFF53BDEB), // design-lint: ok (شاشة معاينة للمطوّرين: بتحاكي ألوان واتساب الحقيقية، مش مسار مستخدم)
                  wavePending:
                      mine ? const Color(0xFF4F8A7E) : const Color(0xFF667781), // design-lint: ok (شاشة معاينة للمطوّرين: بتحاكي ألوان واتساب الحقيقية، مش مسار مستخدم)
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

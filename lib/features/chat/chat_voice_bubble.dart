import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../design/numerals.dart';
import '../../theme/design_tokens.dart';
import 'voice_waveform.dart';

/// فقاعة الرسالة الصوتية.
///
/// ودجت عرض بس: كل اللي محتاجاه من الشات بيوصل كمعاملات — وقت الرسالة
/// والتكات جايين كـ[meta] جاهز، والمدة من [seconds]، وستايل النص من
/// [style]. عشان كده إعادة بناء الشات مش شرط لإعادة رسم الفقاعة.
///
/// موضع التشغيل بيوصل كـ[ValueListenable]: النبضة الواحدة بتعيد بناء
/// الفقاعة الشغالة بس (جوه [RepaintBoundary])، مش الشات كله.
///
/// العرض من مدة التسجيل: القصيرة أضيق والطويلة بتوصل للسقف (زي واتساب)،
/// والارتفاع مجموع الموجة وصف الميتا فمابيتغيّرش مع المدة.
class ChatVoiceBubble extends StatelessWidget {
  const ChatVoiceBubble({
    super.key,
    required this.path,
    required this.playing,
    required this.playingPath,
    required this.position,
    required this.seconds,
    required this.total,
    required this.meta,
    required this.style,
    required this.speed,
    required this.onToggle,
    required this.onSeek,
    required this.onCycleSpeed,
  });

  /// مسار المرفق في التخزين — منه بنجيب الملف المحلي اللي بيترسم منه الموجة.
  final String path;

  /// الرسالة دي هي اللي بتتشغّل دلوقتي؟
  final bool playing;

  /// الملف اللي بيتشغّل فعلًا (ملف على الجهاز، أو لينك موقّع على الويب).
  final String? playingPath;

  /// موضع التشغيل الحالي.
  final ValueListenable<Duration> position;

  /// مدة التسجيل بالثواني (اللي بتتعرض والرسالة واقفة).
  final int seconds;

  /// المدة الكاملة اللي بيتحسب عليها موضع الموجة.
  final Duration total;

  /// وقت الرسالة وعلامة القراءة، جاهزين من الشات (نفس ميتا فقاعات النص).
  final Widget meta;

  /// ستايل نص المدة — نفس ستايل وقت الرسالة اللي جنبه.
  final TextStyle style;

  /// سرعة التشغيل الحالية (1x / 1.5x / 2x).
  final double speed;

  /// تشغيل/إيقاف.
  final VoidCallback onToggle;

  /// نقل موضع التشغيل من الموجة.
  final ValueChanged<Duration> onSeek;

  /// الزرار الصغير اللي بيقلب السرعة وقت التشغيل.
  final VoidCallback onCycleSpeed;

  /// ذاكرة صغيرة للموجات: نفس الملف ما يتستخرجش كل مرة.
  static final Map<String, Future<File?>> _files = <String, Future<File?>>{};

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(context.radii.pill),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // على شاشة أضيق من العرض الثابت بناخد المتاح بدل ما نفيض بره
            // الفقاعة؛ العرض بيفضل ثابت على نفس الشاشة.
            final double wanted = widthForSeconds(seconds);
            final double width = constraints.maxWidth.isFinite &&
                    constraints.maxWidth < wanted
                ? constraints.maxWidth
                : wanted;
            // الموجة بتاخد اللي فاضل بعد زرار التشغيل والفراغ اللي جنبه.
            final double waveWidth = width - Sizes.avatarChatHeader - Space.u10;

            Widget content(Duration at) {
              return Row(
                children: <Widget>[
                  Container(
                    // المواصفة: زر التشغيل 36 (توكن 36 الوحيد حاليًا).
                    height: Sizes.avatarChatHeader,
                    width: Sizes.avatarChatHeader,
                    decoration: BoxDecoration(
                      // المواصفة: زر التشغيل ذهبي بأيقونة onAccentGold.
                      color: context.colors.accentGold,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      size: 22, // design-lint: ok (نقل حرفي لمقاس 22 من الشات، مفيش توكن ليه)
                      color: context.colors.onAccentGold,
                    ),
                  ),
                  const SizedBox(width: Space.u10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          height: Sizes.voiceWaveHeight,
                          child: _wave(context, waveWidth, at),
                        ),
                        const SizedBox(height: Space.u2),
                        // الصف الرفيع: المدة، وقت الرسالة، وعلامة القراءة —
                        // على طرف الفقاعة زي واتساب. الارتفاع ثابت عشان
                        // الفقاعة ما تتغيّرش لما زرار السرعة يظهر.
                        SizedBox(
                          height: Sizes.voiceMetaRowHeight,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Directionality(
                              textDirection: TextDirection.rtl,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    formatVoiceDuration(
                                      playing ? at.inSeconds : seconds,
                                    ),
                                    // المدة بتتحرك كل ثانية أثناء التشغيل:
                                    // أرقام بعرض ثابت عشان العرض ما يهزش.
                                    style: style.copyWith(
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: Space.u6),
                                  meta,
                                  if (playing) ...<Widget>[
                                    const SizedBox(width: Space.u6),
                                    GestureDetector(
                                      onTap: onCycleSpeed,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: Space.u6,
                                          vertical: Space.u1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: context.colors.card,
                                          borderRadius: BorderRadius.circular(
                                            context.radii.pill,
                                          ),
                                        ),
                                        child: Text(
                                          formatVoiceSpeed(speed),
                                          style: context.typography.meta
                                              .copyWith(
                                            color: context.colors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            if (!playing) {
              return SizedBox(width: width, child: content(Duration.zero));
            }
            return SizedBox(
              width: width,
              child: ValueListenableBuilder<Duration>(
                valueListenable: position,
                builder: (BuildContext context, Duration at, Widget? _) =>
                    content(at),
              ),
            );
          },
        ),
      ),
    );
  }

  /// الموجة: الحقيقية وقت التشغيل، والملف المحلي وقت السكون، وأيقونة لو
  /// الملف لسه ما اتنزّلش (مفيش موجة مزيفة).
  Widget _wave(BuildContext context, double waveWidth, Duration at) {
    if (playing && playingPath != null) {
      return VoiceWaveform(
        path: playingPath!,
        position: at,
        total: total,
        onSeek: onSeek,
        width: waveWidth,
        height: Sizes.voiceWaveHeight,
      );
    }
    return FutureBuilder<File?>(
      // الـfuture محفوظ لكل مسار: بناء واحد جديد مع كل إعادة رسم كان
      // بيرجّع الموجة لأيقونة وتاني، نفس علة الرفّة.
      // get مش lookup: الملف الصغير بيتنزّل مرة ويتحفظ، فالموجة بتبان من
      // غير ما المستخدم يدوس تشغيل الأول (lookup كان بيرجّع أيقونة بس).
      future: _files.putIfAbsent(path, () => MediaCache.instance.get(path)),
      builder: (BuildContext context, AsyncSnapshot<File?> snapshot) {
        final file = snapshot.data;
        if (file == null) {
          return SizedBox(
            width: waveWidth,
            height: Sizes.voiceWaveHeight,
            child: Icon(
              Icons.graphic_eq_rounded,
              size: Sizes.iconSm,
              color: context.colors.textSecondary,
            ),
          );
        }
        return VoiceWaveform(
          path: file.path,
          position: Duration.zero,
          total: total,
          // الدوس على الموجة والرسالة واقفة بيشغّلها (زي زرار التشغيل).
          onSeek: (Duration target) => onToggle(),
          width: waveWidth,
          height: Sizes.voiceWaveHeight,
        );
      },
    );
  }
}

/// عرض فقاعة الصوت من المدة: القصيرة أضيق، والطويلة بتقف عند السقف.
///
/// قبل كده كان العرض ثابت لكل الرسايل، فثانية واحدة و١٠٠ ثانية ليهم نفس
/// الحجم — ومش ممكن تعرف مدة الرسالة من شكلها.
double widthForSeconds(int seconds) {
  final clamped = seconds.clamp(0, Sizes.voiceBubbleFullAtSeconds);
  return Sizes.voiceBubbleMinWidth +
      (Sizes.voiceBubbleWidthPerSecond * clamped);
}

/// مدة الرسالة الصوتية بصيغة m:ss بأرقام عربية-هندية.
String formatVoiceDuration(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return Ar.digits('$minutes:${rest.toString().padLeft(2, '0')}');
}

/// «1x» و«1.5x» و«2x» — زي واتساب، من غير «2.0x».
String formatVoiceSpeed(double speed) {
  if (speed == speed.roundToDouble()) return '${Ar.number(speed.round())}x';
  return '${Ar.digits(speed.toStringAsFixed(1))}x';
}

import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// مقاس الأفاتار من التوكنز، فالشاشة ما بتكتبش رقم.
enum RsAvatarSize {
  sm(Sizes.avatarSm),
  md(Sizes.avatarMd),

  /// صف قائمة المحادثات (48dp من الـAPK).
  list(Sizes.listAvatar),
  lg(Sizes.avatarLg);

  const RsAvatarSize(this.diameter);

  final double diameter;
}

/// حالة الاتصال اللي بتترسم نقطة عليها.
enum RsPresence { none, online, away, offline }

/// أفاتار واحد لكل التطبيق: صورة أو حرف، وحلقة اختيارية بفاصل ٢dp،
/// ونقطة اتصال.
///
/// الحلقة بتترسم بحشوة [Sizes.storyRingGap] (٢) وسُمك
/// [Sizes.storyRingWidth]، فالفاصل بين الصورة والحلقة مساحة خلفية فعلية
/// مش خط أبيض — وده اللي بيمنع الحلقة إنها تلزق في الصورة على الخلفيات
/// الغامقة.
///
/// [RsAvatar.child] للنواة الجاهزة: [UserAvatar] في قايمة المحادثات بتحمّل
/// الصورة من الكاش بنفسها، فبنلفّها هنا بدل ما نعيد كتابة التحميل.
class RsAvatar extends StatelessWidget {
  const RsAvatar({
    super.key,
    this.image,
    this.name,
    this.size = RsAvatarSize.md,
    this.ringColor,
    this.presence = RsPresence.none,
    this.semanticLabel,
  }) : customChild = null;

  /// نسخة بنواة جاهزة بتترسم جوه الدايرة (بتتقص بـ[ClipOval]).
  const RsAvatar.child({
    super.key,
    required this.customChild,
    this.name,
    this.size = RsAvatarSize.md,
    this.ringColor,
    this.presence = RsPresence.none,
    this.semanticLabel,
  }) : image = null;

  /// صورة الأفاتار. null يعني بنرسم أول حرف من [name].
  final ImageProvider? image;

  /// نواة جاهزة (أفاتار بيحمّل صورته بنفسه). مش بتتجمع مع [image].
  final Widget? customChild;

  /// الاسم اللي بيتاخد منه أول حرف، وبيتقرا في قارئ الشاشة.
  final String? name;

  final RsAvatarSize size;

  /// لون الحلقة (حلقة الستوري/التحديد). null يعني مفيش حلقة.
  final Color? ringColor;

  final RsPresence presence;

  /// نص بديل لقارئ الشاشة؛ الافتراضي [name].
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.p;
    final diameter = size.diameter;

    final core = Container(
      width: diameter,
      height: diameter,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.elevated,
        shape: BoxShape.circle,
      ),
      child: customChild != null
          ? ClipOval(child: customChild)
          : image == null
              ? Center(
                  child: Text(
                    _initial(name),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: diameter * Sizes.avatarInitialRatio,
                      fontWeight: FontWeight.w600,
                      height: 1.28,
                      leadingDistribution: TextLeadingDistribution.even,
                    ),
                  ),
                )
              : Image(
                  image: image!,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                ),
    );

    Widget avatar = core;
    if (ringColor != null) {
      avatar = Container(
        padding: const EdgeInsets.all(Sizes.storyRingGap),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ringColor!, width: Sizes.storyRingWidth),
        ),
        child: core,
      );
    }

    if (presence == RsPresence.none) {
      return Semantics(label: semanticLabel ?? name, image: true, child: avatar);
    }

    final dot = size == RsAvatarSize.sm ? Space.u8 : Space.u10;
    return Semantics(
      label: semanticLabel ?? name,
      image: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          avatar,
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                color: _presenceColor(palette),
                shape: BoxShape.circle,
                border: Border.all(color: palette.bg, width: Sizes.borderWidth),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _presenceColor(AppPalette palette) => switch (presence) {
        RsPresence.online => palette.accent,
        RsPresence.away => palette.gold,
        RsPresence.offline || RsPresence.none => palette.textMuted,
      };

  /// أول حرف فعلي من الاسم. بنشيل المسافات والعلامات اللي مش حروف
  /// (زي «~» أو «+» في أسماء مستعارة) عشان ما نرسمش رمز بدل حرف.
  static String _initial(String? name) {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) return '؟';
    for (final rune in trimmed.runes) {
      final char = String.fromCharCode(rune);
      if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(char)) {
        return char.toUpperCase();
      }
    }
    return String.fromCharCode(trimmed.runes.first);
  }
}

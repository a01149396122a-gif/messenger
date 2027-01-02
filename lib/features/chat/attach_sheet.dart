import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../design/widgets/camera_glyph.dart';

/// عناصر ورقة المرفقات الثمانية بترتيب واتساب (ب-١٤ في `wa-design-system`):
/// مستند · الصور ومقاطع الفيديو · الكاميرا · مقطع صوتي · جهة اتصال ·
/// استطلاع رأي · مناسبة · ملصق جديد.
enum AttachAction {
  document,
  gallery,
  camera,
  audio,
  contact,
  poll,
  event,
  sticker,
}

/// ورقة المرفقات: كارت فوق مربّع الكتابة، ٤ أعمدة × صفّين، كل عنصر أيقونة
/// ملوّنة مصمتة ٤٨×٤٨ والاسم تحتها.
///
/// كانت قبل كده ٣ شرائح نصّية (المعرض / ملفات وصوت / كاميرا) — والمرجع
/// بيقول ٨ عناصر بأيقونات ملوّنة زي واتساب. الشرائح النصّية كمان كانت
/// بتاكل سطرين فوق الكومبوزر على ٣٦٠dp.
///
/// البند اللي لسه مش مبني (`comingSoon`) بيظهر باهت ومكتوب عليه «قريبًا»
/// بدل ما يبقى زرار ميّت: المستخدم يشوف إنه موجود ومش جاهز، مش يدوس
/// ومفيش حاجة تحصل.
class AttachSheet extends StatelessWidget {
  const AttachSheet({
    super.key,
    required this.onSelected,
    this.comingSoon = const <AttachAction>{},
  });

  final ValueChanged<AttachAction> onSelected;

  /// عناصر مالهاش مسار إرسال في التطبيق لحد دلوقتي.
  final Set<AttachAction> comingSoon;

  /// ترتيب العرض من اليمين (RTL) — زي واتساب بالحرف.
  static const List<AttachAction> _order = <AttachAction>[
    AttachAction.document,
    AttachAction.gallery,
    AttachAction.camera,
    AttachAction.audio,
    AttachAction.contact,
    AttachAction.poll,
    AttachAction.event,
    AttachAction.sticker,
  ];

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u8,
        Space.u8,
        Space.u8,
        Space.u4,
      ),
      child: Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(Corners.medium),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.u8,
            vertical: Space.u12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _row(context, _order.sublist(0, 4)),
              const SizedBox(height: Space.u8),
              _row(context, _order.sublist(4)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, List<AttachAction> actions) {
    return Row(
      children: <Widget>[
        for (final AttachAction action in actions)
          Expanded(child: _tile(context, action)),
      ],
    );
  }

  Widget _tile(BuildContext context, AttachAction action) {
    final bool soon = comingSoon.contains(action);
    final _AttachSpec spec = _spec(action);
    return Semantics(
      button: true,
      enabled: !soon,
      label: soon ? '${spec.label} — قريبًا' : spec.label,
      child: InkWell(
        key: ValueKey<String>('attach-${action.name}'),
        borderRadius: BorderRadius.circular(Corners.medium),
        onTap: () => onSelected(action),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.u6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: Space.u48,
                height: Space.u48,
                decoration: BoxDecoration(
                  color: soon
                      ? spec.color.withValues(alpha: Opacities.a38)
                      : spec.color,
                  borderRadius: BorderRadius.circular(Radii.r12),
                ),
                alignment: Alignment.center,
                child: spec.camera
                    // الكاميرا أيقونة مرسومة مصمتة زي واتساب (و-٢)، مش
                    // أيقونة خط — نفس الشكل اللي في الكومبوزر.
                    ? const CameraGlyph(size: Sizes.iconLg, color: IconInk.onColor)
                    : Icon(spec.icon, size: Sizes.iconLg, color: IconInk.onColor),
              ),
              const SizedBox(height: Space.u4),
              Text(
                spec.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12, // design-lint: ok (تسمية صغيرة تحت أيقونة ٤٨)
                  height: 1.2,
                  color: soon
                      ? context.colors.textDisabled
                      : context.colors.textPrimary,
                ),
              ),
              if (soon)
                Text(
                  'قريبًا',
                  style: TextStyle(
                    fontSize: 10, // design-lint: ok (وسم حالة)
                    height: 1.2,
                    color: context.colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static _AttachSpec _spec(AttachAction action) {
    switch (action) {
      case AttachAction.document:
        return const _AttachSpec(
          'مستند',
          Icons.insert_drive_file_rounded,
          AttachColors.document,
        );
      case AttachAction.gallery:
        return const _AttachSpec(
          'الصور ومقاطع الفيديو',
          Icons.photo_library_rounded,
          AttachColors.gallery,
        );
      case AttachAction.camera:
        return const _AttachSpec(
          'الكاميرا',
          Icons.photo_camera,
          AttachColors.camera,
          camera: true,
        );
      case AttachAction.audio:
        return const _AttachSpec(
          'مقطع صوتي',
          Icons.mic_rounded,
          AttachColors.audio,
        );
      case AttachAction.contact:
        return const _AttachSpec(
          'جهة اتصال',
          Icons.person_rounded,
          AttachColors.contact,
        );
      case AttachAction.poll:
        return const _AttachSpec(
          'استطلاع رأي',
          Icons.bar_chart_rounded,
          AttachColors.poll,
        );
      case AttachAction.event:
        return const _AttachSpec(
          'مناسبة',
          Icons.event_rounded,
          AttachColors.event,
        );
      case AttachAction.sticker:
        return const _AttachSpec(
          'ملصق جديد',
          Icons.emoji_emotions_rounded,
          AttachColors.sticker,
        );
    }
  }
}

class _AttachSpec {
  const _AttachSpec(this.label, this.icon, this.color, {this.camera = false});

  final String label;
  final IconData icon;
  final Color color;

  /// العنصر بيتحط بأيقونة الكاميرا المرسومة بدل أيقونة Material.
  final bool camera;
}

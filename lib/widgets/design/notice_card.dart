import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../theme/design_tokens.dart';
import 'pressable.dart';

/// لون حالة كارت الإشعار: شريط جانبي + تلوين الأيقونة.
enum AppNoticeTone { primary, success, danger, warning }

/// كارت الإشعار الموحّد داخل التطبيق.
///
/// لغة واحدة لكل تنبيه بيظهر جوه التطبيق (رسالة جديدة، إشارة، مكالمة،
/// تفاعل، حالة جديدة، شريط أوفلاين/طابور، تنبيه تحديث أو خطأ): نفس الإطار
/// والحد والاستدارة، شريط رفيع عند `start` بلون الحالة، أفاتار صغير، وقت
/// بالأرقام العربية-الهندية، وظل عائم.
///
/// الكارت مش بيتحكم في مدة بقائه ولا في مكانه — اللي بيرصّه (شريط، توست،
/// قايمة) هو اللي بيقرر يمسحه إمتى، بيستخدم [AppTiming.stripHold] أو
/// [AppTiming.toastHold]. الكارت بيضمن:
/// - دخول بـ[AppMotion.normal] و[AppMotion.emphasizedCurve] (وبصفر حركة
///   لما الحركة تتقفل — بيظهر كامل على طول).
/// - استجابة ضغط بـ[AppMotion.fast] وطبقة `pressedOverlay` من [Pressable]،
///   من غير تصغير (كارت مش زرار).
/// - أقل هدف لمس [Sizes.touchTargetMin] لو عليه [onTap].
class AppNoticeCard extends StatelessWidget {
  const AppNoticeCard({
    super.key,
    required this.title,
    this.body,
    this.time,
    this.tone = AppNoticeTone.primary,
    this.leading,
    this.initial,
    this.trailing,
    this.onTap,
    this.semanticLabel,
  }) : assert(
          leading == null || initial == null,
          'اختار leading أو initial — مش الاتنين',
        );

  /// العنوان: سطر واحد، بياخد العرض المتاح ويقصّ بثلاث نقط.
  final String title;

  /// سطر الشرح (نص الرسالة أو «رسالة جديدة» حسب إعداد المعاينة).
  final String? body;

  /// وقت الإشعار. بيتعرض بـ[Ar.clock] — مفيش تنسيق وقت برا [Ar].
  final DateTime? time;

  /// لون الحالة: الشريط الجانبي وحبرة الأفاتار.
  final AppNoticeTone tone;

  /// عنصر في البداية (أفاتار جاهز أو أيقونة). بياخد [Sizes.avatarSm] جوّه
  /// مربّع بنفس المقاس.
  final Widget? leading;

  /// حرف بديل لما مفيش أفاتار (أول حرف من اسم المرسل).
  final String? initial;

  /// عنصر في النهاية (زرار رد سريع أو إغلاق) — لازم هدفه ≥ 48.
  final Widget? trailing;

  final VoidCallback? onTap;

  /// وصف عربي لقارئ الشاشة. لو فاضي بيتقرا العنوان والشرح.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;
    final motion = context.motion;
    final toneColor = _toneColor(context);
    final radius = BorderRadiusDirectional.circular(Radii.r16);

    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // الشريط الجانبي عند start: لون الحالة، بعرض خطوة صغيرة من سكيل
        // المسافات، وبياخد استدارة الكارت من ناحيته.
        Container(
          width: Space.u4,
          constraints: const BoxConstraints(minHeight: Space.u48),
          decoration: BoxDecoration(
            color: toneColor,
            borderRadius: BorderRadiusDirectional.horizontal(
              start: Radius.circular(Radii.r16),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u12,
              Space.u12,
              Space.u12,
              Space.u12,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (leading != null || initial != null) ...<Widget>[
                  SizedBox.square(
                    dimension: Sizes.avatarSm,
                    child: leading ?? _InitialAvatar(initial: initial!, tone: toneColor),
                  ),
                  const SizedBox(width: Space.u12),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typography.listTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                      if (body != null) ...<Widget>[
                        const SizedBox(height: Space.u2),
                        Text(
                          body!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: typography.subtitle.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (time != null) ...<Widget>[
                  const SizedBox(width: Space.u8),
                  Text(
                    Ar.clock(time!),
                    style: typography.meta.copyWith(color: tokens.textSecondary),
                  ),
                ],
                if (trailing != null) ...<Widget>[
                  const SizedBox(width: Space.u4),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ],
    );

    final card = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: onTap == null ? 0 : Sizes.touchTargetMin,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.card,
          borderRadius: radius,
          border: Border.all(color: tokens.border, width: Sizes.borderWidth),
          boxShadow: context.shadows.floating,
        ),
        child: ClipRRect(borderRadius: radius, child: content),
      ),
    );

    final interactive = onTap == null
        ? card
        : Pressable(
            // كارت: طبقة الضغط بس من غير تصغير (زي صفوف القوايم).
            scale: 1,
            borderRadius: radius,
            child: Material(
              color: tokens.card,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                customBorder: RoundedRectangleBorder(borderRadius: radius),
                child: card,
              ),
            ),
          );

    // الدخول: 200ms + emphasizedCurve، زحف خفيف من end مع fade. لما الحركة
    // تتقفل، المدة صفر فالكارت بيظهر كامل في حالته النهائية فورًا.
    final entering = TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: motion.normal,
      curve: motion.emphasizedCurve,
      builder: (BuildContext context, double t, Widget? child) {
        final bool rtl = Directionality.of(context) == TextDirection.rtl;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset((rtl ? 1 : -1) * Space.u8 * (1 - t), 0),
            child: child,
          ),
        );
      },
      child: interactive,
    );

    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticLabel,
      child: entering,
    );
  }

  Color _toneColor(BuildContext context) {
    final tokens = context.colors;
    return switch (tone) {
      AppNoticeTone.primary => tokens.primary,
      AppNoticeTone.success => tokens.success,
      AppNoticeTone.danger => tokens.danger,
      AppNoticeTone.warning => tokens.warning,
    };
  }
}

/// أفاتار حرف بديل: دايرة بلون الحالة وحرف واحد.
class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({required this.initial, required this.tone});

  final String initial;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.withValues(alpha: Opacities.a16),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          // اسم فاضي (أو مسافات) بيخلّي `characters.first` يرمي StateError
          // ويكسر الكارت كله — بنرجع لنقطة بدل ما نقع.
          initial.characters.isEmpty ? '•' : initial.characters.first,
          style: context.typography.bodyStrong.copyWith(color: tone),
        ),
      ),
    );
  }
}

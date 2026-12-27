import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';
import './pressable.dart';

/// شكل الزرار.
enum AppButtonVariant {
  /// ممتلئ بلون العلامة: الإجراء الأساسي في الشاشة.
  filled,

  /// محدود بإطار: إجراء ثانوي واضح.
  outlined,

  /// نص بس: إجراء خفيف جوه قايمة أو كارت.
  text,
}

/// زرار التطبيق الواحد: ثلاثة أنواع، ارتفاع 48، استدارة r12، وحالات
/// معطّل وتحميل.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.filled,
    this.icon,
    this.loading = false,
    this.expanded = false,
    this.autofocus = false,
    this.focusNode,
    this.haptic = PressHaptic.none,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;

  /// بيحمّل: بيقفل الزرار ويحط مؤشر بدل النص من غير ما الشكل ينطّ.
  final bool loading;

  /// ياخد عرض السطر كله.
  final bool expanded;

  final bool autofocus;
  final FocusNode? focusNode;

  /// رد لمسي عند الضغط. الافتراضي مفيش؛ الأحداث الكبيرة بس هي اللي
  /// بتاخد [PressHaptic.impact].
  final PressHaptic haptic;

  bool get _enabled => onPressed != null && !loading;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    final (background, foreground, border) = switch (variant) {
      // التعطيل: كارت + نص معطّل — نفس حالة settingsPrimaryButton
      // وزرارات الثيم، مش لون الحد.
      AppButtonVariant.filled => (
          _enabled ? tokens.primary : tokens.card,
          _enabled ? tokens.onPrimary : tokens.textDisabled,
          null,
        ),
      // الثانوي: رمادي واحد للنص والإطار. الأخضر محجوز للإجراء الأساسي،
      // ولو الشاشة عايزة إجراء أخضر محدود بإطار بتبعت variant تاني.
      AppButtonVariant.outlined => (
          tokens.surface,
          _enabled ? tokens.textSecondary : tokens.textDisabled,
          _enabled ? tokens.textSecondary : tokens.border,
        ),
      // النص لوحده: من غير خلفية، وإلا بيبان كمستطيل على الشاشة.
      AppButtonVariant.text => (
          Colors.transparent,
          _enabled ? tokens.primary : tokens.textDisabled,
          null,
        ),
    };

    final radius = BorderRadiusDirectional.circular(Radii.r12);

    final content = loading
        ? SizedBox.square(
            dimension: Sizes.iconMd,
            child: CircularProgressIndicator(
              strokeWidth: Sizes.ringSpread,
              color: foreground,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: Sizes.iconMd, color: foreground),
                const SizedBox(width: Space.u8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: typography.button.copyWith(color: foreground),
                ),
              ),
            ],
          );

    final button = Semantics(
      button: true,
      enabled: _enabled,
      label: label,
      value: loading ? 'بيحمّل' : null,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: Space.u48,
          minWidth: Sizes.touchTargetMin,
        ),
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: border == null
                ? BorderSide.none
                : BorderSide(color: border, width: Sizes.borderWidth),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _enabled ? onPressed : null,
            focusNode: focusNode,
            autofocus: autofocus,
            customBorder: RoundedRectangleBorder(borderRadius: radius),
            // الضغط ملك [Pressable] (طبقة + تصغير). لو سيبنا InkWell
            // بيرسم دايرته الرمادية كمان، الزرار بيدّي ردّين مختلفين في
            // نفس اللحظة. الهوفر والتركيز بس هما اللي بيفضلوا هنا.
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            overlayColor: WidgetStateProperty.resolveWith(
              (Set<WidgetState> states) {
                if (states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)) {
                  return context.p.accent.withValues(alpha: Opacities.a08);
                }
                return null;
              },
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.u20,
                vertical: Space.u12,
              ),
              child: Center(widthFactor: 1, heightFactor: 1, child: content),
            ),
          ),
        ),
      ),
    );

    // استجابة الضغط: scale 0.97 في 120ms (صف ٤٧). الـoverlay من الـInkWell.
    final pressable = Pressable(
      enabled: _enabled,
      haptic: haptic,
      // الشكل معروف هنا (r12): طبقة الضغط بترسم DecoratedBox بنفس
      // الاستدارة بدل color filter.
      borderRadius: BorderRadius.circular(Radii.r12),
      child: button,
    );
    return expanded
        ? SizedBox(width: double.infinity, child: pressable)
        : pressable;
  }
}

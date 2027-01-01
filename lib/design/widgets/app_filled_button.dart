import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import './pressable.dart';

/// `FilledButton` بلفّة [Pressable]: نفس الزرار بالظبط، بس بيصغّر لـ0.97 أول
/// ما الصباع تنزل (100ms، [AppMotion.pressIn]) ويرجع في 150ms
/// ([AppMotion.fast]) — نفس استجابة `AppButton` و`settingsPrimaryButton`.
///
/// الزرار الداخلي لسه `FilledButton` حقيقي، فالستايل اللي جاي من الثيم
/// (`filledButtonTheme`) والـfinders في التستات بتشتغل زي ما هي.
///
/// الطبقة (الـoverlay) مش من هنا: الزرار بيدّيها من الثيم، عشان مايبقاش
/// فيه لونين ضغط فوق بعض. اللفّة دي مسؤولة عن التصغير بس.
///
/// [loading] هو حالة التحميل الموحّدة: بيقفل الزرار ويحط مؤشر بحجم
/// [Sizes.iconMd] مكان المحتوى، وبلون نص الزرار نفسه (من [style] أو من
/// الثيم) — فمفيش زرار بيرسم مؤشره بلون مختلف، ومفيش قفزة في العرض لأن
/// المؤشر بيقعد في نفس مكان المحتوى.
class AppFilledButton extends StatelessWidget {
  const AppFilledButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.loading = false,
  })  : icon = null,
        tonal = false;

  /// أيقونة + نص: نفس `FilledButton.icon` (المعامل اسمه `label` زي الأصل).
  const AppFilledButton.icon({
    super.key,
    required this.onPressed,
    required this.icon,
    required Widget label,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.loading = false,
  })  : child = label,
        tonal = false;

  /// أيقونة + نص بلون ثانوي: نفس `FilledButton.tonalIcon`.
  const AppFilledButton.tonalIcon({
    super.key,
    required this.onPressed,
    required this.icon,
    required Widget label,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.loading = false,
  })  : child = label,
        tonal = true;

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final bool tonal;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;

  /// بيحمّل: الزرار مقفول والمؤشر بدل المحتوى. الشكل ما بينطّش لأن
  /// المؤشر بياخد نفس مقاس سطر النص.
  final bool loading;

  /// لون المؤشر = لون نص الزرار في نفس الحالة (المعطّلة وقت التحميل)،
  /// عشان المؤشر ما يطلعش أخضر على زرار أحمر أو أسود على زرار ذهبي.
  Color _spinnerColor(BuildContext context, Set<WidgetState> states) {
    final Color? fromStyle = style?.foregroundColor?.resolve(states);
    if (fromStyle != null) return fromStyle;
    final ButtonStyle? themed = Theme.of(context).filledButtonTheme.style;
    return themed?.foregroundColor?.resolve(states) ??
        Theme.of(context).colorScheme.onPrimary;
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !loading;
    final Set<WidgetState> states = enabled
        ? const <WidgetState>{}
        : const <WidgetState>{WidgetState.disabled};

    final Widget content = loading
        ? SizedBox.square(
            dimension: Sizes.iconMd,
            child: CircularProgressIndicator(
              strokeWidth: Sizes.ringSpread,
              color: _spinnerColor(context, states),
            ),
          )
        : child;

    final Widget button;
    if (icon == null || loading) {
      button = FilledButton(
        onPressed: enabled ? onPressed : null,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        child: content,
      );
    } else if (tonal) {
      button = FilledButton.tonalIcon(
        onPressed: enabled ? onPressed : null,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        icon: icon!,
        label: content,
      );
    } else {
      button = FilledButton.icon(
        onPressed: enabled ? onPressed : null,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        icon: icon!,
        label: content,
      );
    }

    return Pressable(
      enabled: enabled,
      // الطبقة من الزرار نفسه (الثيم) — هنا التصغير بس.
      overlay: false,
      child: button,
    );
  }
}

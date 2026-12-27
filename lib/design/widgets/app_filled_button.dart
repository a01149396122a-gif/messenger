import 'package:flutter/material.dart';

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
class AppFilledButton extends StatelessWidget {
  const AppFilledButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
    this.focusNode,
    this.autofocus = false,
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
  })  : child = label,
        tonal = true;

  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final bool tonal;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final Widget button;
    if (icon == null) {
      button = FilledButton(
        onPressed: onPressed,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        child: child,
      );
    } else if (tonal) {
      button = FilledButton.tonalIcon(
        onPressed: onPressed,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        icon: icon!,
        label: child,
      );
    } else {
      button = FilledButton.icon(
        onPressed: onPressed,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        icon: icon!,
        label: child,
      );
    }

    return Pressable(
      enabled: onPressed != null,
      // الطبقة من الزرار نفسه (الثيم) — هنا التصغير بس.
      overlay: false,
      child: button,
    );
  }
}

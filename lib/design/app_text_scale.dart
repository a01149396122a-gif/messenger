import 'package:flutter/material.dart';

import '../data/app_settings.dart';

/// تكبير الخط على مستوى التطبيق كله.
///
/// بضرب حجم خط النظام (اللي المستخدم بيظبطه من إعدادات الموبايل) في مقياس
/// التطبيق (الإعدادات → المحادثات → حجم الخط)، وبعدها بيقفل الناتج بين
/// [minScale] و[maxScale] عشان الشاشات ماتتكسرش عند أقصى تكبير.
///
/// بيتلف مرة واحدة حوالين كل الشاشات في app.dart، فكل نص في التطبيق
/// (الإعدادات، البروفايل، الدخول، المحادثة) بيتكبر مع بعض.
class AppTextScale extends StatelessWidget {
  const AppTextScale({super.key, required this.child});

  final Widget child;

  /// أقل تكبير مقبول (النظام مابيصغّرش أكتر من كده).
  static const double minScale = 0.85;

  /// أقصى تكبير التطبيق بيدعمه من غير ما يتكسر.
  static const double maxScale = 2.0;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: AppSettings.instance.textScale,
      child: child,
      builder: (context, factor, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: _ScaledText(
              base: media.textScaler,
              factor: factor,
              min: minScale,
              max: maxScale,
            ),
          ),
          child: child!,
        );
      },
    );
  }
}

/// مقياس نص مركّب: خط النظام × مقياس التطبيق، مقفول بين حدّين.
class _ScaledText extends TextScaler {
  const _ScaledText({
    required this.base,
    required this.factor,
    required this.min,
    required this.max,
  });

  final TextScaler base;
  final double factor;
  final double min;
  final double max;

  @override
  double scale(double fontSize) {
    final scaled = base.scale(fontSize * factor);
    final ratio = fontSize == 0 ? 1.0 : scaled / fontSize;
    final clamped = ratio.clamp(min, max);
    return fontSize * clamped;
  }

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _ScaledText &&
      other.base == base &&
      other.factor == factor &&
      other.min == min &&
      other.max == max;

  @override
  int get hashCode => Object.hash(base, factor, min, max);
}

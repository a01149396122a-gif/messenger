import 'package:flutter/material.dart';

import '../../theme/owner_console_tokens.dart';

/// نسبة التباين بين لونين بنفس معادلة WCAG 2.1:
/// `(الأفتح + 0.05) / (الأغمق + 0.05)`.
///
/// 4.5 هي حد AA للنص العادي، و3 للخط الكبير. اللوحة بتستخدم
/// [OwnerConsoleTokens.minContrast] عشان النص الصغير يفضل مقروء.
double contrastRatio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double lighter = la > lb ? la : lb;
  final double darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// تباين لون مع خلفية OLED — المرجع اللي اللوحة بتحكم عليه.
double contrastOnOled(Color color) =>
    contrastRatio(color, OwnerConsoleTokens.contrastBackdrop);

/// شكل اللون الوحيد اللي اللوحة بتقبله: `#RRGGBB`.
final RegExp hexColorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

/// بيقرا `#RRGGBB` ويرجّع null لو الشكل غلط (مش بيرمي).
Color? parseHexColor(String raw) {
  final String value = raw.trim();
  if (!hexColorPattern.hasMatch(value)) return null;
  final int rgb = int.parse(value.substring(1), radix: 16);
  return Color(OwnerConsoleTokens.opaqueArgb | rgb);
}

/// `#RRGGBB` من لون، بنفس الشكل اللي الحقل بيقبله.
String hexFromColor(Color color) {
  final int rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

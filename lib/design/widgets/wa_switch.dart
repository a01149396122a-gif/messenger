import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// مفتاح تشغيل/إيقاف بمقاسات واتساب: المسار 40×24 والمقبض ~16.
///
/// ليه Transform.scale مش مفتاح مرسوم من الأول؟ مفتاح Material عرضه 52
/// وارتفاعه 32، وواتساب 40×24 — النسبة 0.77 بالظبط. التصغير بيدي نفس
/// المقاس المقاس من غير ما نفقد سلوك المفتاح القياسي (السحب، قارئ
/// الشاشة، والتركيز بالكيبورد)، وأي اختبار بيدوّر على `Switch` بيفضل
/// لاقيه لأنه فعلاً موجود في الشجرة — مش نسخة مرسومة بمقاس تاني.
///
/// الألوان من الباليت: الباليت الافتراضية (waDark) هي واتساب نفسها،
/// فالمشغّل بيطلع `#21C063` والمقبض `#0B141A`. المقفول بياخد لون الكانفس
/// (`#0B1014`) مش `#1D1F1F` بتاع واتساب: صفوفنا قاعدة على كارت
/// (`#1F272A`)، فدرجة أغمق من اللي حوالين المفتاح بتدي نفس الفرق البصري
/// اللي واتساب بيرسمه على صفحته.
class WaSwitch extends StatelessWidget {
  const WaSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// اسم المفتاح لقارئ الشاشة. الصف كله بيدّي المعنى عادةً، فده اختياري.
  final String? semanticLabel;

  /// نسبة التصغير: 52×32 (Material) × 0.77 ≈ 40×24.6 (واتساب).
  static const double scale = 0.77; // design-lint: ok (نسبة مقاسة)

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: semanticLabel,
      child: Transform.scale(
        scale: scale,
        transformHitTests: false,
        child: Switch(
          value: value,
          onChanged: onChanged,
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.onAccentGold
                : colors.textSecondary,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? colors.accentGold
                : colors.chatCanvas,
          ),
          trackOutlineColor: const WidgetStatePropertyAll<Color>(
            Colors.transparent,
          ),
          trackOutlineWidth: const WidgetStatePropertyAll<double>(0),
        ),
      ),
    );
  }
}

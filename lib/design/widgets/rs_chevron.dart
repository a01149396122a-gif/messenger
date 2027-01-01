import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// سهم «قدام» في صف بيتفتح.
///
/// في واجهة عربية السهم لازم يشاور شمال، وفي إنجليزية يمين. [Icon] في
/// Flutter 3.50 مابتقلبش أيقونة الاتجاه لوحدها، و`textDirection` على
/// الأيقونة مالوش تأثير على chevron — فالصفوف اللي كانت بتحط
/// `Icon(Icons.chevron_right, textDirection: TextDirection.rtl)` كانت
/// بتفضل مشاور يمين في الواجهة العربية (اتشاف في لقطة شاشة).
/// هنا السهم بيترسم مرة واحدة ويتقلب بـ[Transform.flip] حسب اتجاه الكتابة.
class RsChevron extends StatelessWidget {
  const RsChevron({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // Icons.chevron_right في Flutter 3.50 معاها matchTextDirection،
    // فالمحرّك بيقلبها لوحده في RTL. أي Transform.flip زيادة بيقلبها
    // تاني وترجع تشاور يمين — وده اللي كان بيحصل قبل التصليح ده.
    return Icon(
      Icons.chevron_right_rounded,
      size: size ?? Sizes.iconMd,
      color: color ?? context.p.textMuted,
    );
  }
}

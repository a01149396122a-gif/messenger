/// باليتة لوحة الملصقات.
///
/// ألوانها ثابتة ومستقلة عن باليتة المحادثة: اللوحة سطح داكن خاص بيها
/// (زي واتساب) مش بيتغيّر مع ثيم التطبيق.
library;

import 'package:flutter/painting.dart';

abstract final class StickerTokens {
  static const Color panelBackground = Color(0xFF13181C);
  static const Color selectedModeBackground = Color(0xFF1F2C34);
  static const Color headerMuted = Color(0xFF8E9C9B);
  static const Color modeMuted = Color(0xFF8696A0);
  static const Color modeSelected = Color(0xFFFFFFFF);

  /// أخضر زر «إضافة ملصق» في رأس اللوحة.
  static const Color addGreen = Color(0xFF25D366);
}

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/chat_colors.dart';
import '../chat/chat_wallpaper_layer.dart';

/// خلفية غلاف هيدر الإعدادات: نفس نقشة ورق الحائط الافتراضية اللي في
/// المحادثات (فريم ١٠٤ من فيديو المرجع)، بدل تدرّج لوني.
///
/// النقشة نفسها من [DoodleWallpaper] — مش نسخة تانية مرسومة بالإيد — عشان
/// أي تعديل على النقشة يبان في المكانين.
class SettingsCoverBackdrop extends StatelessWidget {
  const SettingsCoverBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(color: chat.chatBackground),
        DoodleWallpaper(
          color: chat.incomingText.withValues(alpha: dark ? 0.10 : 0.12),
        ),
      ],
    );
  }
}

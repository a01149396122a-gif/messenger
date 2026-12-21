import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';

/// ألوان شاشة المحادثة لازم تتبع نفس نظام الألوان الواحد: تغيير البريست أو
/// الوضع بيغيّر الفقاعات والوقت والعلامات معاه، مش لوحة تانية منفصلة.
void main() {
  test('ألوان المحادثة بتتبع البريست والوضع', () {
    for (final preset in ThemePreset.values) {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.build(preset: preset, brightness: brightness);
        final chat = theme.extension<AppChatColors>();
        final colors = AppTheme.colorsFor(
          preset: preset,
          brightness: brightness,
        );
        expect(chat, isNotNull, reason: '$preset/$brightness');
        final accents = theme.extension<AppAccents>()!;
        // الوضع الفاتح لسه على الأخضر الغامق لحد ما صاحب المشروع يختار
        // الفاتح؛ الغامق بياخد قيمة التوكن.
        final pendingLight = brightness == Brightness.light;
        expect(
          chat!.outgoingBubble,
          pendingLight ? const Color(0xFF007F5F) : colors.bubbleOutgoingBg,
        );
        expect(chat.incomingBubble, colors.bubbleIncomingBg);
        expect(chat.incomingText, colors.bubbleIncomingText);
        expect(chat.incomingTime, accents.metaRead);
        expect(chat.statusRead, colors.tickRead);
        expect(chat.sendBtnBg, accents.accentSolid);
        expect(chat.chatBackground, colors.chatCanvas);
        expect(chat.topBarBg, colors.card);
      }
    }
  });
}

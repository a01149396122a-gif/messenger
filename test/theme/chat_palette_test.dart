import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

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
        expect(chat!.outgoingBubble, colors.bubbleOutgoingBg);
        expect(chat.incomingBubble, colors.bubbleIncomingBg);
        expect(chat.outgoingText, colors.bubbleOutgoingText);
        expect(chat.outgoingTime, colors.bubbleOutgoingMeta);
        expect(chat.incomingTime, colors.bubbleIncomingMeta);
        expect(chat.statusRead, colors.tickRead);
        expect(chat.sendBtnBg, colors.primary);
        expect(chat.chatBackground, colors.chatCanvas);
      }
    }
  });
}

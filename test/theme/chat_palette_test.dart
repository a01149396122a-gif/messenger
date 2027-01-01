import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:messenger/theme/app_palette.dart';

/// ألوان شاشة المحادثة لازم تتبع نفس نظام الألوان الواحد: تغيير البريست أو
/// الوضع بيغيّر الفقاعات والوقت والعلامات معاه، مش لوحة تانية منفصلة.
void main() {
  test('ألوان المحادثة هي الباليت المختارة بالحرف', () {
    // الجسر الوحيد بين الباليت وشاشة المحادثة هو `toChatColors`، فالمقارنة
    // الصح هي مع نفس الدالة — مش مع أعضاء الباليت الخام (بعضها بيرجع
    // لبدائل، زي وقت الرسالة اللي بيرجع `metaIn ?? textMuted`).
    for (final palette in AppPalette.presets) {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.build(brightness: brightness, palette: palette);
        final chat = theme.extension<AppChatColors>();
        expect(chat, isNotNull, reason: '${palette.name}/$brightness');
        final expected = palette.toChatColors();
        final String tag = '${palette.name}/$brightness';
        // `AppChatColors` مالوش ==، فبنقارن الأدوار اللي الشاشة بترسم بيها.
        expect(chat!.chatBackground, expected.chatBackground, reason: tag);
        expect(chat.incomingBubble, expected.incomingBubble, reason: tag);
        expect(chat.outgoingBubble, expected.outgoingBubble, reason: tag);
        expect(chat.incomingText, expected.incomingText, reason: tag);
        expect(chat.outgoingText, expected.outgoingText, reason: tag);
        expect(chat.incomingTime, expected.incomingTime, reason: tag);
        expect(chat.outgoingTime, expected.outgoingTime, reason: tag);
        expect(chat.statusSent, expected.statusSent, reason: tag);
        expect(chat.statusRead, expected.statusRead, reason: tag);
        expect(chat.sendBtnBg, expected.sendBtnBg, reason: tag);
        expect(chat.sendBtnIcon, expected.sendBtnIcon, reason: tag);
        expect(chat.topBarBg, expected.topBarBg, reason: tag);
      }
    }
  });
}

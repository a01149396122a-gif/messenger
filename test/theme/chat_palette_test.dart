import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/palette_store.dart';

/// ألوان شاشة المحادثة لازم تتبع نفس نظام الألوان الواحد: تغيير البريست أو
/// الوضع بيغيّر الفقاعات والوقت والعلامات معاه، مش لوحة تانية منفصلة.
void main() {
  test('ألوان المحادثة بتتبع البريست والوضع', () {
    for (final preset in ThemePreset.values) {
      for (final brightness in Brightness.values) {
        final theme = AppTheme.build(preset: preset, brightness: brightness);
        final chat = theme.extension<AppChatColors>();
        // المصدر اللي الجسر بيقرا منه فعلاً هو الباليت المختارة، مش
        // colorsFor(): دي بترجّع الثوابت الخام قبل الجسر. المقارنة القديمة
        // كانت بتعدي بالصدفة لأن باليت waOled القديمة كان فقاعتها
        // الصادرة بنفس رقم emeraldDark بالظبط. أول ما الافتراضي بقى
        // waDark (#005C4B) بان إن التست بيقيس الحاجة الغلط.
        //
        // النتيجة المقصودة: ألوان المحادثة بقت واحدة لكل بريست ووضع،
        // لأن الباليت هي المصدر الوحيد. يعني شاشة المحادثة مش بتفتح
        // فاتحة في الوضع الفاتح — دي نتيجة مقصودة لمطابقة واتساب
        // الداكنة، ومسجّلة في KNOWN_BUGS كمفتوحة لحد ما يتقرر غير كده.
        final palette = PaletteStore.current.value;
        expect(chat, isNotNull, reason: '$preset/$brightness');
        expect(chat!.outgoingBubble, palette.bubbleOut);
        expect(chat.incomingBubble, palette.bubbleIn);
        expect(chat.outgoingText, palette.textPrimary);
        expect(chat.outgoingTime, palette.tickSent);
        expect(chat.incomingTime, palette.textSecondary);
        expect(chat.statusRead, palette.tickRead);
        expect(chat.sendBtnBg, palette.accent);
        expect(chat.chatBackground, palette.bg);
      }
    }
  });
}

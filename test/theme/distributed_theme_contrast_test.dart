// تباين الثيم اللي التطبيق بيرسم بيه فعلًا.
//
// `component_contrast_test` بيقيس `AppTheme.colorsFor(...)`، وهي tints معتمة
// محسوبة بـ`alphaBlend`. اللي بيوصل للشاشة مختلف: الثيم الموزّع
// (`AppTheme.dark()`) بيحطّ أدوار شفافة (زي `selectedRowBg` بـ16% و
// `border` بـ15%)، فرقم التباين الحقيقي بيتحسب بعد التركيب فوق الخلفية
// اللي بيتقيس عليها. القياس الخام بـ`computeLuminance()` على لون شفاف
// بيقرا لمعان الـRGB بتاعه لوحده، وده اللي كان بيطلّع 2.03:1 للنص على
// خلفية التحديد بينما الحقيقي 12.78:1.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

double _contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  final double l1 = lum(a);
  final double l2 = lum(b);
  final double hi = math.max(l1, l2);
  final double lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

/// التباين اللي العين بتشوفه: الخلفية بتتركّب فوق السطح الأول، وبعدها
/// النص/الحد الشفاف بيتركّب فوق الخلفية الناتجة — مش فوق السطح على طول.
double _drawn(Color fg, Color bg, Color backdrop) {
  final Color base = Color.alphaBlend(bg, backdrop);
  return _contrast(Color.alphaBlend(fg, base), base);
}

void main() {
  late AppColors palette;
  late AppChatColors chat;
  late Color backdrop;

  Future<void> pumpTheme(WidgetTester tester, ThemeData theme) async {
    await tester.pumpWidget(
      MaterialApp(theme: theme, home: const Scaffold(body: SizedBox.shrink())),
    );
    await tester.pump();
    final BuildContext context = tester.element(find.byType(Scaffold));
    palette = Theme.of(context).extension<AppColors>()!;
    chat = AppChatColors.from(palette, brightness: theme.brightness);
    // أغمق سطح في الثيم هو الخلفية اللي كل حاجة بتترسم فوقها في الآخر.
    backdrop = palette.surface;
  }

  testWidgets('الثيم الموزّع: كل نص 4.5:1 على الخلفية المرسومة',
      (WidgetTester tester) async {
    await pumpTheme(tester, AppTheme.dark());
    final Map<String, (Color, Color)> pairs = <String, (Color, Color)>{
      'textPrimary/surface': (palette.textPrimary, palette.surface),
      'textPrimary/card': (palette.textPrimary, palette.card),
      'textPrimary/chatCanvas': (palette.textPrimary, palette.chatCanvas),
      'textPrimary/selectedRowBg': (palette.textPrimary, palette.selectedRowBg),
      'textSecondary/selectedRowBg':
          (palette.textSecondary, palette.selectedRowBg),
      'textPrimary/unreadHighlightBg':
          (palette.textPrimary, palette.unreadHighlightBg),
      'textSecondary/unreadHighlightBg':
          (palette.textSecondary, palette.unreadHighlightBg),
      'textSecondary/card': (palette.textSecondary, palette.card),
      'textSecondary/surface': (palette.textSecondary, palette.surface),
      'onPrimary/primary': (palette.onPrimary, palette.primary),
      'onDanger/danger': (palette.onDanger, palette.danger),
      'onWarning/warning': (palette.onWarning, palette.warning),
      'onSuccess/success': (palette.onSuccess, palette.success),
      'unreadBadgeText/unreadBadgeBg':
          (palette.unreadBadgeText, palette.unreadBadgeBg),
      'storyLiveText/storyLiveBadge':
          (palette.storyLiveText, palette.storyLiveBadge),
      'bubbleIncomingText/bubbleIncomingBg':
          (palette.bubbleIncomingText, palette.bubbleIncomingBg),
      'bubbleIncomingMeta/bubbleIncomingBg':
          (palette.bubbleIncomingMeta, palette.bubbleIncomingBg),
      'bubbleOutgoingText/bubbleOutgoingBg':
          (palette.bubbleOutgoingText, palette.bubbleOutgoingBg),
      'bubbleOutgoingMeta/bubbleOutgoingBg':
          (palette.bubbleOutgoingMeta, palette.bubbleOutgoingBg),
      'onMedia/mediaCanvas': (palette.onMedia, palette.mediaCanvas),
      'reactionSelectedText/reactionSelectedBg':
          (chat.reactionSelectedText, chat.reactionSelectedBg),
      'reactionText/reactionBg': (chat.reactionText, chat.reactionBg),
    };
    pairs.forEach((String name, (Color, Color) pair) {
      final (Color fg, Color bg) = pair;
      final double ratio = _drawn(fg, bg, backdrop);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: '$name على الثيم الموزّع تباينه '
            '${ratio.toStringAsFixed(2)}:1 (أقل من 4.5:1)',
      );
    });
  });

  testWidgets('الثيم الموزّع: الحدود والأيقونات 3:1 بعد التركيب',
      (WidgetTester tester) async {
    await pumpTheme(tester, AppTheme.dark());
    // الأدوار اللي مش شفافة بتتقاس زي ما هي.
    final Map<String, (Color, Color)> opaque = <String, (Color, Color)>{
      'danger/card': (palette.danger, palette.card),
      'warning/card': (palette.warning, palette.card),
      'inputFieldBorder/inputFieldBg':
          (chat.inputFieldBorder, chat.inputFieldBg),
      'barDivider/card': (chat.barDivider, palette.card),
      'primary/selectedRowBg': (palette.primary, palette.selectedRowBg),
      'online/chatCanvas': (chat.online, chat.chatBackground),
    };
    opaque.forEach((String name, (Color, Color) pair) {
      final (Color fg, Color bg) = pair;
      final double ratio = _drawn(fg, bg, backdrop);
      expect(
        ratio,
        greaterThanOrEqualTo(3.0),
        reason: '$name على الثيم الموزّع تباينه '
            '${ratio.toStringAsFixed(2)}:1 (أقل من 3:1)',
      );
    });
  });

  testWidgets('الثيم الموزّع: الحدود الرفيعة ديكورية وباينة',
      (WidgetTester tester) async {
    await pumpTheme(tester, AppTheme.dark());

    // الحدود في الباليت شفافة 15%، فبترسم فعليًا 1.03:1 على الكارت. الحدود
    // دي **ديكورية** (فواصل وكروت) مش عنصر تحكم، فمش عليها حد WCAG 3:1 —
    // وده قرار مقصود: سايبينها رفيعة زي واتساب. اللي بنضمنه هنا إنها
    // باينة عن الخلفية أصلًا (≥1.2:1) وإنها ما تختفيش لو حد غيّر الألفا.
    // الرقم الخام اللي في `component_contrast_test` (4.98) مش اللي العين
    // شايفاه، لأنه بيقيس اللون قبل التركيب.
    final double borderOnCard = _drawn(palette.border, palette.card, backdrop);
    expect(borderOnCard, greaterThanOrEqualTo(1.2),
        reason: 'حد الكارت المرسوم تباينه ${borderOnCard.toStringAsFixed(2)}:1 '
            '— الحدود الديكورية لازم تفضل باينة (≥1.2:1)');
  });

  testWidgets('الوضع الفاتح بياخد نفس باليت الغامق (قرار مقصود)',
      (WidgetTester tester) async {
    await pumpTheme(tester, AppTheme.light());
    final AppColors fromLight = palette;
    await pumpTheme(tester, AppTheme.dark());
    expect(fromLight.textPrimary, palette.textPrimary,
        reason: 'الوضع الفاتح اختلف عن الغامق — القرار إن مفيش وضع فاتح');
    expect(fromLight.surface, palette.surface);
  });
}

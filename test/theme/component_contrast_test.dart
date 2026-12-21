import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

/// تباين المكوّنات في الأوضاع الأربعة: بريست emerald/ocean × نهاري/ليلي.
///
/// الحدود من WCAG: 4.5:1 لأي نص (1.4.3) و3:1 للحدود والأيقونات والعناصر
/// غير النصية (1.4.11). الاختبار بيقيس الألوان النهائية اللي بتوصل للشاشة،
/// مش التوكنز الخام: أي شفافية فوق خلفية مجهولة بتتحسب غلط هنا، وده بالظبط
/// اللي كان بيحصل في شارة التفاعل المختارة.
double _contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  final l1 = lum(a);
  final l2 = lum(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

String _ratio(Color a, Color b) => _contrast(a, b).toStringAsFixed(2);

void main() {
  for (final preset in ThemePreset.values) {
    for (final brightness in Brightness.values) {
      final mode = '$preset/${brightness.name}';
      final colors = AppTheme.colorsFor(preset: preset, brightness: brightness);
      final accents = brightness == Brightness.dark
          ? AppAccents.emeraldDark
          : AppAccents.emeraldLight;
      final chat = AppChatColors.from(
        colors,
        brightness: brightness,
        accents: preset == ThemePreset.ocean
            ? (brightness == Brightness.dark
                ? AppAccents.oceanDark
                : AppAccents.oceanLight)
            : accents,
      );

      group(mode, () {
        test('كل نص 4.5:1', () {
          final pairs = <String, (Color, Color)>{
            'reactionSelectedText/reactionSelectedBg':
                (chat.reactionSelectedText, chat.reactionSelectedBg),
            'reactionText/reactionBg': (chat.reactionText, chat.reactionBg),
            'textPrimary/selectedRowBg': (colors.textPrimary, colors.selectedRowBg),
            'textSecondary/selectedRowBg':
                (colors.textSecondary, colors.selectedRowBg),
            'textPrimary/unreadHighlightBg':
                (colors.textPrimary, colors.unreadHighlightBg),
            'textSecondary/unreadHighlightBg':
                (colors.textSecondary, colors.unreadHighlightBg),
            'onPrimary/primary': (colors.onPrimary, colors.primary),
            'onWarning/warning': (colors.onWarning, colors.warning),
            'onDanger/danger': (colors.onDanger, colors.danger),
            'onSuccess/success': (colors.onSuccess, colors.success),
            'unreadBadgeText/unreadBadgeBg':
                (colors.unreadBadgeText, colors.unreadBadgeBg),
            'storyLiveText/storyLiveBadge':
                (colors.storyLiveText, colors.storyLiveBadge),
          };
          pairs.forEach((name, pair) {
            final (fg, bg) = pair;
            expect(
              _contrast(fg, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$mode $name تباينه ${_ratio(fg, bg)}:1 (أقل من 4.5:1)',
            );
          });
        });

        test('الحدود والأيقونات 3:1', () {
          final pairs = <String, (Color, Color)>{
            'border/card': (colors.border, colors.card),
            'border/surface': (colors.border, colors.surface),
            'reactionBorder/reactionBg': (chat.reactionBorder, chat.reactionBg),
            // حقل الكتابة والفاصل الشعري مش حدود تفاعلية: الحقل بيتفرّق
            // بلون التعبئة، والفاصل مقصود إنه ما يبانش. ليهم اختبار فصل
            // لوحده تحت (1.15:1)، مش 3:1.
            'primary/selectedRowBg': (colors.primary, colors.selectedRowBg),
            'primary/unreadHighlightBg':
                (colors.primary, colors.unreadHighlightBg),
            'unreadBadgeBg/unreadHighlightBg':
                (colors.unreadBadgeBg, colors.unreadHighlightBg),
            'danger/card': (colors.danger, colors.card),
            'warning/card': (colors.warning, colors.card),
            'online/chatCanvas': (chat.online, chat.chatBackground),
          };
          pairs.forEach((name, pair) {
            final (fg, bg) = pair;
            expect(
              _contrast(fg, bg),
              greaterThanOrEqualTo(3.0),
              reason: '$mode $name تباينه ${_ratio(fg, bg)}:1 (أقل من 3:1)',
            );
          });
        });

        test('السطح المتعبّي بيتفرّق عن اللي تحته 1.15:1 أو بخط شعري', () {
          // نفس قاعدة الفقاعة: فصل لوني بسيط أو خط شعري، مش حد تفاعلي.
          bool separated(Color fg, Color bg, Color border) =>
              _contrast(fg, bg) >= 1.15 || border.a > 0;
          expect(
            separated(chat.inputFieldBg, colors.surface, chat.inputFieldBorder),
            isTrue,
            reason: 'حقل الكتابة مش متفرّق عن سطح الشاشة',
          );
          expect(
            separated(
              chat.incomingBubble,
              chat.chatBackground,
              accents.bubbleIncomingBorder,
            ),
            isTrue,
            reason: 'الفقاعة الواردة مش متفرّقة عن الكانفس',
          );
        });

        test('شارة التفاعل المختارة معتمة وباينة فوق كل خلفية', () {
          // الخلفية المعتمة هي الضمان: شفافية فوق خلفية مجهولة هي اللي
          // أنتجت 4.15:1 فوق الكانفس و3.21:1 فوق الفقاعة الصادرة الغامقة.
          expect(
            chat.reactionSelectedBg.a,
            equals(1.0),
            reason: '$mode: خلفية الشارة المختارة لازم تكون معتمة',
          );
          final backdrops = <String, Color>{
            'chatCanvas': colors.chatCanvas,
            'card': colors.card,
            'surface': colors.surface,
            'bubbleIncomingBg': colors.bubbleIncomingBg,
            'bubbleOutgoingBg': colors.bubbleOutgoingBg,
          };
          backdrops.forEach((name, bg) {
            expect(
              _contrast(chat.reactionSelectedBg, bg),
              greaterThanOrEqualTo(3.0),
              reason: '$mode: الشارة فوق $name تباينها '
                  '${_ratio(chat.reactionSelectedBg, bg)}:1',
            );
            expect(
              _contrast(chat.reactionSelectedBorder, bg),
              greaterThanOrEqualTo(3.0),
              reason: '$mode: حد الشارة فوق $name تباينه '
                  '${_ratio(chat.reactionSelectedBorder, bg)}:1',
            );
          });
        });
      });
    }
  }
}

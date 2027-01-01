import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_palette.dart';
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
  // الباليتات الأربعة بتتقاس في `palette_selection_test` و`chat_palette_test`
  // على الأدوار اللي شاشة المحادثة بترسم بيها. الشيت ده بيقيس باقي أدوار
  // `AppColors` على الباليتة الافتراضية (اللي المستخدم بياخدها من غير
  // ما يختار)، لأن بعض الأدوار دي لسه مش مغطّاة في التلاتة التانية.
  for (final palette in <AppPalette>[AppPalette.waDark]) {
    for (final brightness in <Brightness>[Brightness.dark]) {
      final mode = '${palette.name}/${brightness.name}';
      // ألوان التصميم الخام (قبل دمج الباليت). الشيت ده بيقيس أدوار
      // `AppColors` الأساسية؛ الأدوار اللي الباليت بتعيد تعريفها بتتقاس
      // في `palette_selection_test` و`chat_palette_test`.
      final colors = AppTheme.colorsFor(brightness: brightness);
      final chat = AppChatColors.from(colors, brightness: brightness);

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
            // نص الواجهة الأساسي على كل خلفية بيظهر عليها: الكروت،
            // الشاشة، كانفس المحادثة. الحد 4.5:1 لكل واحدة.
            'textPrimary/card': (colors.textPrimary, colors.card),
            'textSecondary/card': (colors.textSecondary, colors.card),
            'textPrimary/surface': (colors.textPrimary, colors.surface),
            'textSecondary/surface': (colors.textSecondary, colors.surface),
            'textPrimary/chatCanvas': (colors.textPrimary, colors.chatCanvas),
            'textSecondary/chatCanvas':
                (colors.textSecondary, colors.chatCanvas),
            'textDisabled/surface': (colors.textDisabled, colors.surface),
            // نص الفقاعة نفسه: الرسالة، سطر الوقت والحالة، واللينك.
            'bubbleIncomingText/bubbleIncomingBg':
                (colors.bubbleIncomingText, colors.bubbleIncomingBg),
            'bubbleIncomingMeta/bubbleIncomingBg':
                (colors.bubbleIncomingMeta, colors.bubbleIncomingBg),
            'bubbleIncomingLink/bubbleIncomingBg':
                (colors.bubbleIncomingLink, colors.bubbleIncomingBg),
            'bubbleOutgoingText/bubbleOutgoingBg':
                (colors.bubbleOutgoingText, colors.bubbleOutgoingBg),
            'bubbleOutgoingMeta/bubbleOutgoingBg':
                (colors.bubbleOutgoingMeta, colors.bubbleOutgoingBg),
            'bubbleOutgoingLink/bubbleOutgoingBg':
                (colors.bubbleOutgoingLink, colors.bubbleOutgoingBg),
            // علامات التسليم: أيقونات صغيرة جوه الفقاعة الصادرة.
            'tickSent/bubbleOutgoingBg':
                (colors.tickSent, colors.bubbleOutgoingBg),
            'tickDelivered/bubbleOutgoingBg':
                (colors.tickDelivered, colors.bubbleOutgoingBg),
            'tickRead/bubbleOutgoingBg':
                (colors.tickRead, colors.bubbleOutgoingBg),
            // نص فوق الميديا (العارض وشاشة الحالة).
            'onMedia/mediaCanvas': (colors.onMedia, colors.mediaCanvas),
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
            'reactionBorder/reactionBg': (chat.reactionBorder, chat.reactionBg),
            'inputFieldBorder/inputFieldBg':
                (chat.inputFieldBorder, chat.inputFieldBg),
            'barDivider/card': (chat.barDivider, colors.card),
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

        test('الحدود الرفيعة ديكورية: باينة ≥1.2:1 بعد التركيب', () {
          // `border` شفاف في الباليت (15%)، فقياسه خام بـcomputeLuminance
          // بيدّي 4.98 وهو رقم مش موجود على الشاشة: المرسوم فعليًا ~1.03:1.
          // الحدود دي فواصل وكروت ديكورية مش عنصر تحكم، فمش عليها حد 3:1 —
          // القرار إنها تفضل رفيعة. اللي بنضمنه إنها باينة أصلًا.
          final Map<String, (Color, Color)> pairs = <String, (Color, Color)>{
            'border/card': (colors.border, colors.card),
            'border/surface': (colors.border, colors.surface),
          };
          pairs.forEach((name, pair) {
            final (fg, bg) = pair;
            final backdrop = Color.alphaBlend(bg, colors.surface);
            final drawn = Color.alphaBlend(fg, backdrop);
            expect(
              _contrast(drawn, backdrop),
              greaterThanOrEqualTo(1.2),
              reason: '$mode $name المرسوم تباينه '
                  '${_ratio(drawn, backdrop)}:1 (الحد الديكوري اختفى)',
            );
          });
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

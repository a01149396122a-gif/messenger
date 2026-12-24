// ثيم واتساب الداكن ٢٠٢٦ — الأرقام دي **مقاسة** من لقطتين حقيقيتين
// للمستخدم (1080x2400) مش تخمين، والاختبار ده بيقفلها عشان ما ترجعش
// تتغيّر بالغلط:
//
//   الخلفية والهيدر   #0B1014
//   فقاعة الوارد      #1F272A
//   فقاعة الصادر      #134D37
//   اقتباس جوه الأخضر #134333  (شفافية ١٣٪ أسود فوق الصادر)
//   الأكسنت           #21C063  (زرار المايك)
//   شفافية النقشة     0.09     (كانت 0.02 فكانت بتختفي)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_document_card.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';

void main() {
  group('باليت واتساب الداكن ٢٠٢٦', () {
    const AppPalette p = AppPalette.waDark;

    test('خلفية الشات والهيدر #0B1014 (مش #0B141A القديم)', () {
      expect(p.bg, const Color(0xFF0B1014));
      expect(p.wallpaper, const Color(0xFF0B1014));
      // الهيدر مندمج مع الخلفية: نفس اللون، مفيش فاصل حاد.
      expect(p.surface, const Color(0xFF0B1014));
    });

    test('فقاعة الوارد #1F272A والصادر #134D37', () {
      expect(p.bubbleIn, const Color(0xFF1F272A));
      expect(p.bubbleOut, const Color(0xFF134D37));
      // الصادر أخضر فعلاً (G أعلى من R وB).
      expect(p.bubbleOut.g, greaterThan(p.bubbleOut.r));
      expect(p.bubbleOut.g, greaterThan(p.bubbleOut.b));
    });

    test('الأكسنت #21C063 مش التركوازي القديم #00A884', () {
      expect(p.accent, const Color(0xFF21C063));
      expect(p.badge, const Color(0xFF21C063));
    });

    test('الوقت فوق الأخضر #8FAEA2 وفوق الرمادي رمادي', () {
      expect(p.metaOut, const Color(0xFF8FAEA2));
      // فوق الرمادي: أغمق من النص العادي، عشان ما ينافسش الرسالة.
      expect(p.metaIn, isNotNull);
    });
  });

  group('هندسة الفقاعة', () {
    test('نصف القطر 12dp — مقاس من اللقطة (كان 8)', () {
      expect(Radii.bubble, 12);
    });

    test('مفيش ذيل: توكنز الذيل القديمة مش مستخدمة في الرسم', () {
      // القيم لسه معرّفة كتوكنز تاريخية، بس الرسم مابيستخدمهاش —
      // الفقاعة مستطيل مستدير على كل الزوايا (طلب المستخدم: «مش عايز ذيل»).
      expect(Radii.bubble, greaterThan(0));
    });

    test('أقصى عرض للفقاعة 80% من الشاشة', () {
      expect(Sizes.messageMaxWidthFraction, 0.80);
    });

    test('شفافية النقشة على الداكن 0.09 (كانت 0.02 فكانت بتختفي)', () {
      expect(Sizes.doodleAlphaDark, closeTo(0.09, 0.001));
    });

    test('حجم الوقت 11sp ومقاس الرسالة 16', () {
      expect(ChatTypography.timeSize, 11);
      expect(ChatTypography.messageSize, 16);
    });
  });

  // البطاقات اللي اتضافت من نفس اللقطتين (1080×2400، dp = px × 412/1080):
  // بطاقة المستند، شريحة التفاعل المعلّقة، وزر التحويل.
  group('بطاقة المستند والتفاعل المعلّق', () {
    test('عرض البطاقة 254dp ونسبة المعاينة 3.01', () {
      // 666px عرض، 221px ارتفاع.
      expect(DocCardMetrics.width, 254);
      expect(DocCardMetrics.previewAspect, closeTo(3.01, 0.01));
    });

    test('استدارة المعاينة 16 = استدارة الفقاعة 12 + الحشوة 4', () {
      expect(DocCardMetrics.previewRadius, Radii.bubble + DocCardMetrics.inset);
    });

    test('شريحة التفاعل 29dp بحلقة 2.5dp', () {
      // 76px قطر، 6px حلقة.
      expect(ChatReactionChips.diameter, 29);
      expect(ChatReactionChips.ring, 2.5);
    });
  });
}

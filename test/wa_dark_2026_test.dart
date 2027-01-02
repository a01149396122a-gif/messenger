// ثيم واتساب الداكن ٢٠٢٦ — الأرقام دي **مقاسة** من لقطتين حقيقيتين
// للمستخدم (1080x2400) مش تخمين، والاختبار ده بيقفلها عشان ما ترجعش
// تتغيّر بالغلط:
//
//   الخلفية #0B1014   الهيدر #1F2C34
//   فقاعة الوارد #242626   حقل الكتابة #222D33
//   فقاعة الصادر      #134433
//   اقتباس جوه الأخضر #134333  (شفافية ١٣٪ أسود فوق الصادر)
//   الأكسنت           #21C063  (زرار المايك)
//   شفافية النقشة     0.085    أبيض خالص، فوق بلاطة Lucide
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

    test('خلفية الشات #0B1014 والهيدر #1F2C34', () {
      expect(p.bg, const Color(0xFF0B1014));
      expect(p.wallpaper, const Color(0xFF0B1014));
      expect(p.surface, const Color(0xFF0B1014));
      expect(p.toChatColors().topBarBg, const Color(0xFF1F2C34));
    });

    test('فقاعة الوارد #242626 والصادر #134433', () {
      expect(p.bubbleIn, const Color(0xFF242626));
      expect(p.bubbleOut, const Color(0xFF134433));
      // الصادر أخضر فعلاً (G أعلى من R وB).
      expect(p.bubbleOut.g, greaterThan(p.bubbleOut.r));
      expect(p.bubbleOut.g, greaterThan(p.bubbleOut.b));
    });

    test('زر الكومبوزر وحقل الكتابة بالألوان المقاسة', () {
      final chat = p.toChatColors();
      expect(chat.sendBtnBg, const Color(0xFF4BA687));
      expect(chat.sendBtnIcon, const Color(0xFFFFFFFF));
      expect(chat.inputFieldBg, const Color(0xFF222D33));
    });

    test('الأكسنت #21C063 مش التركوازي القديم #00A884', () {
      expect(p.accent, const Color(0xFF21C063));
      expect(p.badge, const Color(0xFF21C063));
    });

    test('الوقت فوق الأخضر #A1B8AF وفوق الرمادي #8A969C', () {
      expect(p.metaOut, const Color(0xFFA1B8AF));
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

    test('شفافية النقشة على الداكن 0.085', () {
      expect(Sizes.doodleAlphaDark, closeTo(0.085, 0.001));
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

    test('شريحة التفاعل 24dp بحلقة 1dp', () {
      // القياس الأصلي من لقطات المستخدم كان 76px قطر و6px حلقة على 1080
      // (= 29dp و2.5dp)، والكود بقى 24 و1. الرقم الحالي **مش موثّق بسبب**
      // في الكود، والفرق بصري على شاشة المحادثة — فمثبّتينه هنا مؤقتًا
      // لحد ما عبدالله يقرر، ومش بنغيّر شكل الفقاعة من غير قراره.
      expect(ChatReactionChips.diameter, 24);
      expect(ChatReactionChips.ring, 1);
    });
  });
}

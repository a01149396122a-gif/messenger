import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/ar_text.dart';

/// تطبيع البحث: نفس قواعد ar_norm الحية في القاعدة، زايد الأرقام والإيموجي.
///
/// كل حالة هنا كانت بتفشل قبل التطبيع:
///   - «احمد» مش بيلاقي «أحمد» (ولا العكس) في البحث المحلي ولا في التظليل.
///   - «2024» مش بيلاقي «٢٠٢٤» (ar_norm في القاعدة ما بتحوّلش الأرقام).
///   - «❤» مش بيلاقي «❤️» (محدِّد الإيموجي U+FE0F).
void main() {
  group('normalize', () {
    test('أشكال الألف واحدة', () {
      expect(ArText.normalize('أحمد'), 'احمد');
      expect(ArText.normalize('إحمد'), 'احمد');
      expect(ArText.normalize('آحمد'), 'احمد');
      expect(ArText.normalize('ٱحمد'), 'احمد');
    });

    test('ة وى وؤ وئ', () {
      expect(ArText.normalize('مدرسة'), 'مدرسه');
      expect(ArText.normalize('مصطفى'), 'مصطفي');
      expect(ArText.normalize('مؤمن'), 'مومن');
      expect(ArText.normalize('مسئول'), 'مسيول');
    });

    test('تشكيل وتطويل بيتشالوا', () {
      expect(ArText.normalize('مُحَمَّد'), 'محمد');
      expect(ArText.normalize('مـــدرس'), 'مدرس');
    });

    test('اللاتيني بيصغر والفراغات بتتوحّد', () {
      expect(ArText.normalize('Hello WORLD'), 'hello world');
      expect(ArText.normalize('  a   b  '), 'a b');
    });

    test('الأرقام العربية-الهندية والفارسية بتبقى لاتينية', () {
      expect(ArText.normalize('٠١٢٣٤٥٦٧٨٩'), '0123456789');
      expect(ArText.normalize('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
      expect(ArText.normalize('٢٠٢٤'), '2024');
    });

    test('محدِّدات الإيموجي وعلامات الاتجاه بتتشال', () {
      expect(ArText.normalize('تمام ❤️'), 'تمام ❤');
      expect(ArText.normalize('\u200Fنص\u200F'), 'نص');
    });
  });

  group('matches', () {
    test('شكل الحرف مش بيفرق', () {
      expect(ArText.matches('أحمد جاي بكرة', 'احمد'), isTrue);
      expect(ArText.matches('احمد جاي بكرة', 'أحمد'), isTrue);
      expect(ArText.matches('مدرسة', 'مدرسه'), isTrue);
    });

    test('الأرقام بالشكلين', () {
      expect(ArText.matches('الفاتورة ٢٠٢٤', '2024'), isTrue);
      expect(ArText.matches('الفاتورة 2024', '٢٠٢٤'), isTrue);
      expect(ArText.matches('الفاتورة ۲۰۲۴', '2024'), isTrue);
    });

    test('الإيموجي بمحدِّد ومن غيره', () {
      expect(ArText.matches('تمام ❤️', '❤'), isTrue);
      expect(ArText.matches('تمام ❤', '❤️'), isTrue);
    });

    test('أكتر من كلمة: كلهم موجودين بأي ترتيب', () {
      expect(ArText.matches('علي راح البيت', 'البيت علي'), isTrue);
      expect(ArText.matches('علي راح البيت', 'علي الشغل'), isFalse);
    });

    test('كلمة مش موجودة', () {
      expect(ArText.matches('أحمد جاي', 'محمد'), isFalse);
    });
  });

  group('queryVariants', () {
    test('استعلام عربي عادي = صيغة واحدة (مفيش نداء زايد للسيرفر)', () {
      expect(ArText.queryVariants('احمد'), <String>['احمد']);
    });

    test('استعلام فيه أرقام بيبعت الشكلين', () {
      final variants = ArText.queryVariants('2024');
      expect(variants, contains('2024'));
      expect(variants, contains('٢٠٢٤'));
      expect(variants, contains('۲۰۲۴'));
    });

    test('استعلام فيه إيموجي بيبعت النسخة من غير المحدِّد', () {
      expect(ArText.queryVariants('❤️'), contains('❤'));
    });
  });

  group('matchesIn (التظليل)', () {
    test('بيظلّل النص الأصلي كامل مش المطبَّع', () {
      const text = 'رأيت أحمد امبارح';
      final ranges = ArText.matchesIn(text, 'احمد');
      expect(ranges, hasLength(1));
      expect(text.substring(ranges.first.start, ranges.first.end), 'أحمد');
    });

    test('بيظلّل كل التكرارات', () {
      const text = 'مدرسة و مدرسة تانية';
      final ranges = ArText.matchesIn(text, 'مدرسه');
      expect(ranges, hasLength(2));
      for (final r in ranges) {
        expect(text.substring(r.start, r.end), 'مدرسة');
      }
    });

    test('الأرقام: بيظلّل الرقم المخزَّن بالشكل التاني', () {
      const text = 'الفاتورة ٢٠٢٤ خلصت';
      final ranges = ArText.matchesIn(text, '2024');
      expect(ranges, hasLength(1));
      expect(text.substring(ranges.first.start, ranges.first.end), '٢٠٢٤');
    });

    test('مفيش مطابقة = مفيش نطاقات', () {
      expect(ArText.matchesIn('أحمد', 'محمد'), isEmpty);
    });

    test('الإيموجي بمحدِّد: التظليل بيقع على الحرف نفسه', () {
      const text = 'تم ❤️';
      final ranges = ArText.matchesIn(text, '❤');
      expect(ranges, hasLength(1));
      expect(text.substring(ranges.first.start, ranges.first.end), '❤');
    });
  });

  test('٥٠٠٠ رسالة: البحث المحلي بيفضل سريع', () {
    final messages = <String>[
      for (var i = 0; i < 5000; i++) 'رسالة رقم $i من أحمد عن الفاتورة ٢٠٢٤',
    ];
    final watch = Stopwatch()..start();
    var hits = 0;
    for (final m in messages) {
      if (ArText.matches(m, 'احمد 2024')) hits++;
    }
    watch.stop();
    expect(hits, 5000);
    // الحد واسع عن قصد (بيئة CI بطيئة)؛ الغرض إنه يمسك انحدار فاضح زي
    // تطبيع O(n²) مش قياس دقيق.
    expect(watch.elapsedMilliseconds, lessThan(2000),
        reason: 'البحث المحلي على ٥٠٠٠ رسالة خد ${watch.elapsedMilliseconds}ms');
  });
}

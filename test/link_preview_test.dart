import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/link_preview_service.dart';
import 'package:messenger/features/chat/link_preview_card.dart';

void main() {
  group('استخراج اللينك من نص الرسالة', () {
    test('لينك واحد بيتطلع زي ما هو', () {
      expect(
        singleLinkIn('شوف الفيديو ده https://example.com/watch?v=3'),
        'https://example.com/watch?v=3',
      );
    });

    test('نص من غير لينك بيرجع null', () {
      expect(singleLinkIn('رسالة عادية'), isNull);
      expect(singleLinkIn(''), isNull);
    });

    test('أكتر من لينك = مفيش كارت', () {
      expect(
        singleLinkIn('https://a.example/one و https://b.example/two'),
        isNull,
      );
    });

    test('نفس اللينك مكرر بيتحسب واحد', () {
      expect(
        singleLinkIn('https://example.com/x وبرضه https://example.com/x'),
        'https://example.com/x',
      );
    });

    test('علامات الترقيم في آخر اللينك بتتشال', () {
      expect(singleLinkIn('اقرا هنا: https://example.com/a.'), 'https://example.com/a');
      expect(singleLinkIn('(https://example.com/b)'), 'https://example.com/b');
      expect(singleLinkIn('https://example.com/c، وبعدين'), 'https://example.com/c');
    });

    test('لينك مش http/https مش بيتعامل كلينك', () {
      expect(singleLinkIn('ftp://example.com/file'), isNull);
    });
  });

  group('تطبيع اللينك والبصمة', () {
    test('السلاش في الآخر والهاشتاج مش بيفرقوا', () {
      expect(normalizeLink('https://Example.com/Path/'), 'https://example.com/Path');
      expect(
        normalizeLink('https://example.com/Path#section'),
        normalizeLink('https://example.com/Path'),
      );
    });

    test('البصمة ثابتة لنفس اللينك ومختلفة للينك تاني', () {
      final a = linkHash('https://example.com/a');
      final b = linkHash('https://example.com/a/');
      final c = linkHash('https://example.com/b');
      expect(a, b);
      expect(a, isNot(c));
      expect(a.length, 64);
    });
  });

  group('خدمة المعاينات', () {
    test('نفس اللينك بيتطلب مرة واحدة بس', () async {
      var calls = 0;
      final service = LinkPreviewService(
        loader: (String url) async {
          calls++;
          return LinkPreview(url: url, title: 'عنوان', siteName: 'example.com');
        },
      );

      final first = await service.previewFor('https://example.com/a');
      final second = await service.previewFor('https://example.com/a/');

      expect(calls, 1);
      expect(first?.title, 'عنوان');
      expect(second?.title, 'عنوان');
    });

    test('الطلب الجاري نفسه بيترجع لو اتنادى مرتين قبل ما يخلص', () async {
      var calls = 0;
      final service = LinkPreviewService(
        loader: (String url) async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return LinkPreview(url: url, title: 'عنوان');
        },
      );

      final results = await Future.wait(<Future<LinkPreview?>>[
        service.previewFor('https://example.com/a'),
        service.previewFor('https://example.com/a'),
      ]);

      expect(calls, 1);
      expect(results.first?.title, 'عنوان');
    });

    test('لينك من غير معاينة بيتحفظ كفاضي ومش بيتطلب تاني', () async {
      var calls = 0;
      final service = LinkPreviewService(
        loader: (String url) async {
          calls++;
          return null;
        },
      );

      expect(await service.previewFor('https://example.com/none'), isNull);
      expect(await service.previewFor('https://example.com/none'), isNull);
      expect(calls, 1);
    });
  });

  group('كارت المعاينة', () {
    testWidgets('رسالة من غير لينك مفيش كارت', (WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MessageLinkPreview(text: 'كلام عادي')),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(InkWell), findsNothing);
    });

    testWidgets('معاينة جاهزة بتعرض العنوان واسم الموقع', (WidgetTester tester) async {
      final service = LinkPreviewService(
        loader: (String url) async => LinkPreview(
          url: url,
          title: 'مثال للموقع',
          siteName: 'example.com',
        ),
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MessageLinkPreview(
            text: 'شوف https://example.com/a',
            service: service,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('مثال للموقع'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
    });

    testWidgets('إعادة البناء مش بتعمل طلب جديد', (WidgetTester tester) async {
      var calls = 0;
      final service = LinkPreviewService(
        loader: (String url) async {
          calls++;
          return LinkPreview(url: url, title: 'عنوان');
        },
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MessageLinkPreview(
            text: 'https://example.com/a',
            service: service,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MessageLinkPreview(
            text: 'https://example.com/a',
            service: service,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(calls, 1);
    });
  });
}

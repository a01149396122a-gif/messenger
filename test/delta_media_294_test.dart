import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:messenger/data/gif_service.dart';
import 'package:messenger/features/chat/attach_sheet.dart';
import 'package:messenger/features/chat/gif_panel.dart';
import 'package:messenger/theme/app_theme.dart' show AppTheme;

/// رد Giphy مصغّر: عنصرين، واحد فيهم بعرض/طول.
String _giphyJson() => jsonEncode(<String, dynamic>{
      'data': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'abc1',
          'title': 'قطة',
          'images': <String, dynamic>{
            'fixed_width': <String, dynamic>{
              'url': 'https://media.example/abc1_small.gif',
              'width': '200',
              'height': '200',
            },
            'original': <String, dynamic>{
              'url': 'https://media.example/abc1.gif',
              'width': '480',
              'height': '270',
            },
          },
        },
        <String, dynamic>{
          'id': 'abc2',
          'title': 'كلب',
          'images': <String, dynamic>{
            'fixed_width': <String, dynamic>{
              'url': 'https://media.example/abc2_small.gif',
            },
            'downsized_medium': <String, dynamic>{
              'url': 'https://media.example/abc2.gif',
            },
          },
        },
      ],
      'pagination': <String, dynamic>{'total_count': 2, 'count': 2, 'offset': 0},
    });

Widget _host(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: child),
    );

void main() {
  group('ورقة المرفقات (ب-١٤)', () {
    testWidgets('٨ عناصر بترتيب واتساب، والاستطلاع والمناسبة «قريبًا»',
        (WidgetTester tester) async {
      final List<AttachAction> tapped = <AttachAction>[];
      await tester.pumpWidget(_host(AttachSheet(
        comingSoon: const <AttachAction>{
          AttachAction.poll,
          AttachAction.event,
        },
        onSelected: tapped.add,
      )));
      await tester.pumpAndSettle();

      for (final AttachAction action in AttachAction.values) {
        expect(
          find.byKey(ValueKey<String>('attach-${action.name}')),
          findsOneWidget,
          reason: 'البند ${action.name} ناقص من الورقة',
        );
      }
      // العنصران اللي مش جاهزين مكتوب عليهم «قريبًا» — مش زرار ميّت صامت.
      expect(find.text('قريبًا'), findsNWidgets(2));

      await tester.tap(find.byKey(const ValueKey<String>('attach-gallery')));
      expect(tapped, <AttachAction>[AttachAction.gallery]);
    });
  });

  group('GIF (ب-١٥)', () {
    tearDown(GifService.instance.clearCache);

    test('بيرفض بلا مفتاح بسبب مفهوم', () async {
      GifService.instance.debugSetKey(null);
      await expectLater(
        GifService.instance.load(),
        throwsA(isA<GifException>().having(
          (GifException e) => e.failure,
          'failure',
          GifFailure.noKey,
        )),
      );
    });

    test('بيقرا النتايج من Giphy (معاينة + أصل)', () async {
      GifService.instance.debugSetKey('test-key');
      GifService.instance.clearCache();
      final List<Uri> calls = <Uri>[];
      GifService.instance.debugOverrideClient(MockClient((request) async {
        calls.add(request.url);
        return http.Response(_giphyJson(), 200,
            headers: <String, String>{'content-type': 'application/json'});
      }));

      final List<GifItem> items = await GifService.instance.load(query: 'قط');
      expect(items, hasLength(2));
      expect(items.first.id, 'abc1');
      expect(items.first.previewUrl, 'https://media.example/abc1_small.gif');
      expect(items.first.fullUrl, 'https://media.example/abc1.gif');
      expect(items.first.width, 480);
      expect(items.first.aspectRatio, closeTo(480 / 270, 0.001));
      // البحث بيبعت كلمة البحث في الـURL.
      expect(calls.single.queryParameters['q'], 'قط');

      // الكاش: نفس الطلب ما بيبعتش نداء تاني.
      await GifService.instance.load(query: 'قط');
      expect(calls, hasLength(1));
    });

    testWidgets('اللوحة بتبني شبكة من الرد', (WidgetTester tester) async {
      GifService.instance.debugSetKey('test-key');
      GifService.instance.clearCache();
      GifService.instance.debugOverrideClient(MockClient((_) async =>
          http.Response(_giphyJson(), 200,
              headers: <String, String>{'content-type': 'application/json'})));

      await tester.pumpWidget(_host(const GifPanel()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const ValueKey<String>('gif_grid')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('gif-tile-abc1')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('gif-tile-abc2')), findsOneWidget);
    });

    testWidgets('من غير مفتاح: اللوحة بتقول السبب', (WidgetTester tester) async {
      GifService.instance.debugSetKey(null);
      GifService.instance.clearCache();
      await tester.pumpWidget(_host(const GifPanel()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('GIF مش مضبوط على السيرفر'), findsOneWidget);
    });
  });
}

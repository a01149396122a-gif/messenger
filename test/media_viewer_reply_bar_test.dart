import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// شريط «رد» في عارض الوسائط.
///
/// البلاغ (عبدالله): «فيه حقل صغير فيه حرف واحد». السبب كان قرص «رد»
/// ممدود بعرض الشريط كله بـ`Expanded` وجوّه شريط شفاف تاني، فالكلمة
/// بتتقصّ لحرف («رد» ← «ر») والشكل بيبان كأنه خانة كتابة فاضية.
///
/// التست بيثبت الشكل الصح على عرض موبايله (٣٦٠dp):
/// ١) «رد» كلمة كاملة — مش حرف واحد.
/// ٢) الكلمة جوه الشريط بحشوته، مش على حرفه.
/// ٣) الشريط ارتفاعه ٤٨ (نفس مساحة اللمس) والضغط عليه بيرجّع الرسالة.
/// ٤) على ٣٢٠dp الضيق «رد» أيقونة بنفس الـkey — مش حرف مقصوص.
ChatMessage _message() => ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: '',
      type: 'image',
      createdAt: DateTime(2026, 12, 20),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File file;

  final List<int> png = <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
    0x54, 0x78, 0xDA, 0x63, 0xFC, 0xCF, 0xC0, 0x50,
    0x0F, 0x00, 0x04, 0x85, 0x01, 0x80, 0x84, 0xA9,
    0x8C, 0x21, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
    0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer_reply');
    file = File('${dir.path}/photo.png')..writeAsBytesSync(png);
  });

  Future<List<String>> pump(
    WidgetTester tester, {
    required Size size,
  }) async {
    final List<String> replied = <String>[];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: MediaViewer(
        items: <MediaViewerItem>[
          MediaViewerItem(
            path: 'uid-1/photo0.png',
            senderName: 'أنت',
            message: _message(),
          ),
        ],
        chatTitle: 'نور حسن',
        resolveFile: (String path) async => file,
        onReact: (ChatMessage m, String emoji) async => true,
        onReply: (ChatMessage m) => replied.add(m.id),
      ),
    ));
    await tester.pump();
    return replied;
  }

  testWidgets('٣٦٠dp: «رد» كلمة كاملة جوه الشريط، مش حرف على حرفه',
      (tester) async {
    final List<String> replied = await pump(tester, size: const Size(360, 800));

    final Finder pill = find.byKey(const ValueKey<String>('viewer-reply'));
    expect(pill, findsOneWidget);
    expect(find.byIcon(Icons.reply_rounded), findsNothing,
        reason: 'على ٣٦٠ الشريط واسع: كلمة «رد» مش أيقونة');

    final Rect text = tester.getRect(find.text('رد'));
    final Rect bar = tester.getRect(pill);
    // حرف واحد («ر») عرضه ~٦px؛ الكلمة الكاملة أوسع من كده.
    expect(text.width, greaterThan(9), reason: '«رد» بتتقصّ لحرف واحد');
    expect(text.height, greaterThan(14));
    // هامش الشريط ١٢ + حشوته ١٦ = الكلمة على بعد ٢٨ من حرف الشاشة.
    expect(text.right, lessThanOrEqualTo(360 - 24),
        reason: 'الكلمة جوه الشريط، مش ملزوقة على حرفه');
    expect(bar.height, greaterThanOrEqualTo(44),
        reason: 'مساحة اللمس ٤٨ زي أي زر في التطبيق');

    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(replied, <String>['m1']);
  });

  testWidgets('٤١٢dp: نفس الشكل — الكلمة في أول الشريط', (tester) async {
    await pump(tester, size: const Size(412, 915));
    final Rect text = tester.getRect(find.text('رد'));
    expect(text.width, greaterThan(9));
    expect(text.right, lessThanOrEqualTo(412 - 24));
    expect(text.left, greaterThan(100), reason: 'الشريط بيبدأ من أول الصف');
  });

  testWidgets('٣٢٠dp: أيقونة بنفس الـkey بدل حرف مقصوص', (tester) async {
    final List<String> replied = await pump(tester, size: const Size(320, 720));
    expect(find.byKey(const ValueKey<String>('viewer-reply')), findsOneWidget);
    expect(find.text('رد'), findsNothing);
    expect(find.byIcon(Icons.reply_rounded), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('viewer-reply')));
    await tester.pumpAndSettle();
    expect(replied, <String>['m1']);
  });
}

// شريط التقدم ٢px تحت الفيديو، وسبب فشل التحميل + «حاول تاني».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

ChatMessage _video({String id = 'v1'}) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: 2,
      senderId: 'friend',
      content: 'clip.mp4',
      type: 'file',
      createdAt: DateTime(2026, 12, 24, 9, 15),
      metadata: <String, dynamic>{
        // من غير مسار: الصف نفسه ناقص، وده فشل مؤكد من غير شبكة — زي
        // رسالة وصلت من كاش قديم بلا ميتاداتا.
        'name': 'clip.mp4',
        'mime': 'video/mp4',
        'size': 2400000,
        'duration_ms': 14000,
      },
    );

Widget _app(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: Center(child: child)),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('تصنيف سبب الفشل: نت / صلاحية / ملف تلف', () {
    expect(videoFailureReason(Exception('SocketException: Network is unreachable')),
        VideoFailureReason.offline);
    expect(videoFailureReason(Exception('403 Forbidden')),
        VideoFailureReason.denied);
    expect(videoFailureReason(Exception('Decoder init failed: format unsupported')),
        VideoFailureReason.broken);
    expect(videoFailureReason(Exception('حاجة غريبة')),
        VideoFailureReason.unknown);
  });

  test('كل سبب ليه سطر واضح للمستخدم', () {
    expect(videoFailureText(VideoFailureReason.offline), contains('نت'));
    expect(videoFailureText(VideoFailureReason.denied), contains('مسموح'));
    expect(videoFailureText(VideoFailureReason.broken), contains('تلف'));
    expect(videoFailureText(VideoFailureReason.unknown), contains('مش قادر'));
  });

  testWidgets('شريط التقدم ٢px وعرضه بنسبة التشغيل', (tester) async {
    await tester.pumpWidget(_app(
      const SizedBox(
        width: 200,
        child: VideoProgressLine(value: 0.5),
      ),
    ));
    await _settle(tester);
    expect(tester.getSize(find.byType(VideoProgressLine)).height, 2,
        reason: 'الشريط ٢px مش ٤ ولا ٦');
    expect(tester.getSize(find.byType(VideoProgressLine)).width, 200);
  });

  testWidgets('فشل التحميل بيقول السبب وفيه «حاول تاني»', (tester) async {
    await tester.pumpWidget(_app(VideoBubble(message: _video())));
    await _settle(tester);
    // الدوس على الفقاعة بيبدأ التحميل؛ والملف مش موجود في الاختبار.
    await tester.tap(find.byType(VideoBubble));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);

    expect(find.text('الملف تلف أو مش قابل للتشغيل'), findsOneWidget,
        reason: 'السبب بيقول للمستخدم إن المشكلة في الملف');
    expect(find.text('حاول تاني'), findsOneWidget);
    expect(find.byIcon(Icons.videocam_off_outlined), findsOneWidget);
  });

  testWidgets('«حاول تاني» بيرجع المحاولة من غير ما يقفل الشات', (tester) async {
    await tester.pumpWidget(_app(VideoBubble(message: _video(id: 'v-retry'))));
    await _settle(tester);
    await tester.tap(find.byType(VideoBubble));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(find.text('حاول تاني'), findsOneWidget);

    await tester.tap(find.text('حاول تاني'));
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    // لسه نفس الرسالة الناقصة: المحاولة اشتغلت ورجعت بنفس السبب، والشات
    // مفتوح والزرار موجود.
    expect(find.text('حاول تاني'), findsOneWidget);
    expect(find.byType(VideoBubble), findsOneWidget,
        reason: 'الفقاعة لسه مكانها — المحاولة مش بتقفل الشات');
  });
}

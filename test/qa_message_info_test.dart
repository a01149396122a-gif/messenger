import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «معلومات الرسالة»: شيت التفاصيل + زر «احتفظ بالرسالة».
///
/// كل تست بيثبت الفعل (النجمة بتوصل للريبو، والحالة بتتقلب) مش وجود
/// الودجت بس.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
          message(
            id: 'm2',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: 'ردي أنا',
            // وقت ثابت: اللقطة المرجعية بتقارن البكسلات، والوقت الحقيقي
            // كان بيتغيّر كل دقيقة فاللقطة بتفشل دايمًا (0.19–0.23%).
            createdAt: DateTime(2026, 12, 20, 10, 30),
          ),
        ],
      },
    );
  });

  Future<void> openChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    // تلميح التسجيل بيقعد فوق الكومبوزر — بنقفله زي المستخدم.
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
  }

  Future<void> openInfo(WidgetTester tester, String text) async {
    await tester.longPress(find.text(text).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معلومات الرسالة'));
    await tester.pumpAndSettle();
  }

  testWidgets('الشيت بيوري المرسل والوقت والنوع والحالة', (tester) async {
    await openChat(tester);
    await openInfo(tester, 'الرسالة الأولى');
    expect(find.text('معلومات الرسالة'), findsWidgets);
    expect(find.text('الوقت'), findsOneWidget);
    expect(find.text('النوع'), findsOneWidget);
    expect(find.text('الحالة'), findsOneWidget);
    expect(find.text('نص'), findsOneWidget);
    expect(find.text('تم الاستلام'), findsOneWidget,
        reason: 'رسالة الطرف التاني = تم الاستلام');
    // الوقت بصيغة كاملة: يوم + تاريخ + ساعة (الرسالة ٢٠/١٢/٢٠٢٦).
    expect(find.textContaining('٢٠/١٢/٢٠٢٦'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«احتفظ بالرسالة» بتحفظها فعلًا والزر بيتقلب', (tester) async {
    await openChat(tester);
    await openInfo(tester, 'الرسالة الأولى');
    final Finder star = find.byKey(const Key('message_info_star'));
    expect(star, findsOneWidget);
    expect(find.text('احتفظ بالرسالة'), findsOneWidget);
    await tester.tap(star);
    await tester.pumpAndSettle();
    expect(repo.starred.contains('m1'), isTrue,
        reason: 'النجمة لازم توصل للريبو');
    expect(find.text('شيلها من المحفوظات'), findsOneWidget,
        reason: 'الزر لازم يقلب للحالة التانية');
  });

  testWidgets('رسالتي أنا: الحالة «اتبعتت»', (tester) async {
    await openChat(tester);
    await openInfo(tester, 'ردي أنا');
    expect(find.text('اتبعتت'), findsOneWidget);
  });

  testWidgets('SHOT البند في قائمة ⋮', (tester) async {
    await openChat(tester);
    await tester.longPress(find.text('الرسالة الأولى').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('معلومات الرسالة'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/message_info_menu.png'));
  });

  testWidgets('SHOT شيت معلومات الرسالة', (tester) async {
    await openChat(tester);
    await openInfo(tester, 'الرسالة الأولى');
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/message_info.png'));
  });
}

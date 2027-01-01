import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «مشاركة» على سطح ما فيهوش شيت مشاركة (الويب/الاختبار): زمان الضغطة
/// كانت بتقفل القايمة وتضيع في سكوت — لا شيت ولا توست ولا أي أثر.
///
/// المطلوب دلوقتي: النص يتنسخ، والمستخدم يشوف توست بيقول كده.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;
  late List<MethodCall> platformCalls;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    platformCalls = <MethodCall>[];
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(
            id: 'm2',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: 'رسالة عايز أشاركها',
            createdAt: DateTime.now(),
          ),
        ],
      },
    );
  });

  testWidgets('مشاركة بدون شيت نظام: النص بيتنسخ وتوست بيقول كده',
      (WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        platformCalls.add(call);
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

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
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }

    await tester.longPress(find.text('رسالة عايز أشاركها').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاركة'));
    await tester.pumpAndSettle();

    expect(find.text('المشاركة مش متاحة هنا — النص اتنسخ'), findsOneWidget,
        reason: 'الضغطة لازم تطلع حاجة للمستخدم، مش تسكت');

    final MethodCall copy = platformCalls.firstWhere(
      (MethodCall call) => call.method == 'Clipboard.setData',
      orElse: () => throw StateError('مفيش نداء نسخ'),
    );
    expect((copy.arguments as Map<Object?, Object?>)['text'],
        'رسالة عايز أشاركها');
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/kept_messages.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/message_details_screen.dart';
import 'package:messenger/features/chat/widgets/message_context_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شاشة تفاصيل الرسالة + «احتفظ بالرسالة».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final message = ChatMessage(
    id: 'm1',
    chatId: 'chat-1',
    seq: 1,
    senderId: 'friend',
    content: '',
    type: 'image',
    createdAt: DateTime(2026, 12, 24, 21, 7),
    expiresAt: DateTime(2026, 12, 25, 21, 7),
    metadata: <String, dynamic>{
      'path': 'chat-media/m1',
      'mime': 'image/jpeg',
      'size': 1258291,
      'name': 'صورة.jpg',
    },
  );

  Future<void> open(
    WidgetTester tester, {
    String? privateReplyTo,
    String senderName = 'باسم',
    String? deliveryLabel,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: MessageDetailsScreen(
          message: message,
          senderName: senderName,
          deliveryLabel: deliveryLabel,
          privateReplyTo: privateReplyTo,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('بتعرض المرسل والوقت الكامل والنوع والحجم والحالة', (tester) async {
    await open(tester, deliveryLabel: 'اتقرت');
    expect(find.text('باسم'), findsOneWidget);
    expect(find.text('٢٤/١٢/٢٠٢٦ — ٢١:٠٧'), findsOneWidget);
    expect(find.text('صورة'), findsWidgets);
    expect(find.text('١.٢ م.ب'), findsWidgets);
    expect(find.text('اتقرت'), findsOneWidget);
  });

  testWidgets('الرد الخاص بيظهر بس لما يكون موجود', (tester) async {
    await open(tester);
    expect(find.text('رد خاص'), findsNothing);

    await open(tester, privateReplyTo: 'سارة');
    expect(find.text('رد خاص'), findsOneWidget);
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('«احتفظ بالرسالة» بيحفظ فعلًا وبيقدر يترجع', (tester) async {
    await open(tester);
    expect(KeptMessages.instance.contains('m1'), isFalse);

    await tester.tap(find.text('احتفظ بالرسالة'));
    await tester.pumpAndSettle();
    expect(KeptMessages.instance.contains('m1'), isTrue);
    expect(find.text('محتفظ بيها'), findsOneWidget);

    await tester.tap(find.text('محتفظ بيها'));
    await tester.pumpAndSettle();
    expect(KeptMessages.instance.contains('m1'), isFalse);
    expect(find.text('احتفظ بالرسالة'), findsOneWidget);
  });

  testWidgets('منيو الرسالة فيه «تفاصيل الرسالة»', (tester) async {
    final actions = MessageContextAction.buildStandardActions(
      isMine: false,
      hasText: false,
      isPinned: false,
      isStarred: false,
      createdAt: DateTime.now(),
      editWindowSeconds: 900,
      deleteEveryoneSeconds: 3600,
    );
    expect(
      actions.map((a) => a.id),
      contains(MessageContextAction.idDetails),
    );
  });
}

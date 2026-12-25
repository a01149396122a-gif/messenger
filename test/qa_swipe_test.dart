import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// سوايب الصف: يمين = أرشفة، شمال = كتم. الصف المثبّت مايتسحبش.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct(String id, String uid, String name) => ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: <ChatSummary>[
    _direct('c1', 'sara', 'سارة'),
    _direct('c2', 'mona', 'منى'),
  ]);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}


/// فتح شيت خيارات المحادثة: الضغطة المطولة بقت بتبدأ تحديد متعدد،
/// فالشيت المفرد بقى ورا ⋮ اللي في شريط التحديد (مع صف واحد).
Future<void> _openChatSheet(WidgetTester tester, String name) async {
  await tester.longPress(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('S1 السوايب لليمين بيأرشف', (WidgetTester tester) async {
    await _pump(tester);
    await tester.drag(find.text('سارة'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsNothing, reason: 'اتأرشف وخرج من القايمة');
  });

  testWidgets('S2 السوايب للشمال بيكتم', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.drag(find.text('منى'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('منى'), findsOneWidget, reason: 'الكتم مش بيشيل الصف');
    expect(
      repo.calls.any((String c) => c.toLowerCase().contains('mute')),
      isTrue,
      reason: 'الكتم اتنفّذ',
    );
  });

  testWidgets('S3 الصف المثبّت مايتسحبش', (WidgetTester tester) async {
    await _pump(tester);
    await _openChatSheet(tester, 'منى');
    await tester.tap(find.text('ثبّت المحادثة'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('منى'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('منى'), findsOneWidget,
        reason: 'المثبّت مايتأرشفش بالسوايب');
  });
}

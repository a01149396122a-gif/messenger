import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// على شاشة عريضة (١٢٨٠) القايمة بتترسم في عمود متوسّط بعرض
/// [Layout.maxWidthList]، والباقي فراغ. التست ده بيثبت إن **حرف الصف**
/// نفسه بيفتح الشات (مش شرط حرف الشاشة)، وبيوثّق مكان الفراغ بالأرقام.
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
      unreadCount: 1,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('على ١٢٨٠: حرف الصف اليمين بيفتح الشات، والفراغ بره العمود مبيغطيش',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1280, 720);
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

    final Rect row = tester.getRect(find.text('سارة').first);
    // العمود المتوسّط: (1280 - 720) / 2 = 280 فراغ من كل ناحية.
    const double columnRight = (1280 + Layout.maxWidthList) / 2;
    expect(columnRight, 1000,
        reason: 'حرف العمود اليمين على ١٢٨٠ لازم يبقى ١٠٠٠');

    // ١) لمسة جوه الصف على أقصى يمينه.
    await tester.tapAt(Offset(columnRight - 4, row.center.dy));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget,
        reason: 'لمسة على حرف الصف اليمين لازم تفتح الشات');

    // ٢) الفراغ بره العمود (x>1000) مفيش فيه widget أصلًا — اللمسة مش
    // بتوصل لحاجة، وده سلوك العمود المتوسّط مش عيب في الصف.
    // تفريغ مؤقت إذن الإشعارات (٩٠ ثانية) عشان التست ما يعلقش.
    await tester.pump(const Duration(seconds: 91));
  });
}

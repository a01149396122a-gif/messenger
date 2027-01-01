// المؤقّت في صف القايمة: أيقونة بتظهر لما المحادثة عليها رسايل مختفية،
// وبتعيش مع الكتم والشارة والدبوس من غير ما تزنق الصف.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _chat(
  String id,
  String name, {
  int disappearing = 0,
  int unread = 0,
}) =>
    ChatSummary(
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
            userId: 'u-$id',
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 19, 4, 46),
      lastSenderId: 'u-$id',
      unreadCount: unread,
      disappearingSeconds: disappearing,
    );

Future<void> _pump(
  WidgetTester tester, {
  required List<ChatSummary> chats,
  Map<String, ChatFlags> flags = const <String, ChatFlags>{},
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: chats);
  repo.chatFlags.addAll(flags);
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('T1 المؤقّت بيظهر على المحادثة اللي عليها مؤقت',
      (WidgetTester tester) async {
    await _pump(tester, chats: <ChatSummary>[
      _chat('c1', 'سارة', disappearing: 604800),
    ]);
    expect(find.byKey(const Key('chat-timer-c1')), findsOneWidget);
  });

  testWidgets('T2 المحادثة من غير مؤقت مالهاش أيقونة',
      (WidgetTester tester) async {
    await _pump(tester, chats: <ChatSummary>[_chat('c1', 'سارة')]);
    expect(find.byKey(const Key('chat-timer-c1')), findsNothing);
  });

  testWidgets('T3 الـtooltip بيقول المدة', (WidgetTester tester) async {
    await _pump(tester, chats: <ChatSummary>[
      _chat('c1', 'سارة', disappearing: 86400),
    ]);
    expect(find.byTooltip('الرسايل بتختفي بعد ٢٤ ساعة'), findsOneWidget);
  });

  testWidgets('T4 مكتومة + مؤقت: الاتنين بيبانوا مع بعض',
      (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[_chat('c1', 'سارة', disappearing: 604800)],
      flags: <String, ChatFlags>{
        'c1': ChatFlags(mutedUntil: DateTime.now().add(const Duration(days: 3))),
      },
    );
    expect(find.byKey(const Key('chat-timer-c1')), findsOneWidget);
    expect(find.byKey(const Key('chat-muted-c1')), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'مفيش overflow');
  });

  testWidgets('T5 مكتومة + مؤقت + غير مقروءة + مثبّتة: الصف مش بيتزنق',
      (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat('c1', 'سارة', disappearing: 7776000, unread: 12),
      ],
      flags: <String, ChatFlags>{
        'c1': ChatFlags(
          mutedUntil: DateTime.now().add(const Duration(days: 3)),
          pinnedAt: DateTime.now(),
        ),
      },
    );
    expect(find.byKey(const Key('chat-timer-c1')), findsOneWidget);
    expect(find.byKey(const Key('chat-muted-c1')), findsOneWidget);
    expect(find.text('١٢'), findsOneWidget, reason: 'الشارة موجودة');
    expect(tester.takeException(), isNull, reason: 'مفيش overflow في الصف');
    // العمود الشمال لازم يفضل داخل الصف.
    final timer = tester.getRect(find.byKey(const Key('chat-timer-c1')));
    expect(timer.left, greaterThanOrEqualTo(0));
    expect(timer.right, lessThanOrEqualTo(412));
  });

  testWidgets('P1 الدبوس رمادي صغير مش ذهبي', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[_chat('c1', 'سارة')],
      flags: <String, ChatFlags>{'c1': ChatFlags(pinnedAt: DateTime.now())},
    );
    final Icon pin = tester.widget<Icon>(find.byKey(const Key('chat-pin-c1')));
    expect(pin.size, Sizes.iconXs);
    final ThemeData theme =
        Theme.of(tester.element(find.byKey(const Key('chat-pin-c1'))));
    expect(pin.color, theme.extension<AppColors>()!.textSecondary,
        reason: 'الدبوس علامة ترتيب رمادية زي واتساب، مش علامة تنبيه');
  });

  testWidgets('P2 فاصل أتخن بين المثبتة والباقي',
      (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[_chat('c1', 'سارة'), _chat('c2', 'خالد')],
      flags: <String, ChatFlags>{'c1': ChatFlags(pinnedAt: DateTime.now())},
    );
    final Divider divider = tester.widget<Divider>(
      find.byKey(const Key('chat-pinned-divider')),
    );
    expect(divider.thickness, Sizes.dividerThickness * 2,
        reason: 'المجموعتين مش نفس الحاجة، فالفاصل بينهم أتخن');
    expect(find.byKey(const Key('chat-pinned-divider')), findsOneWidget);
  });

  testWidgets('P3 من غير مثبتة مفيش فاصل تخين', (WidgetTester tester) async {
    await _pump(
      tester,
      chats: <ChatSummary>[_chat('c1', 'سارة'), _chat('c2', 'خالد')],
    );
    expect(find.byKey(const Key('chat-pinned-divider')), findsNothing);
  });
}

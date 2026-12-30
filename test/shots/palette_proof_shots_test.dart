@Tags(['golden'])
library;

// إثبات إن اختيار الباليتة بيغيّر التطبيق فعلًا مش شاشة المظهر بس:
// نفس شاشة المحادثة، نفس الرسايل، أربع باليتات مختلفة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

final ChatSummary _chat = ChatSummary(
  id: 'chat-1',
  type: ChatType.direct,
  title: 'سارة',
  members: const <ChatMemberInfo>[
    ChatMemberInfo(
        userId: 'me',
        role: ChatRole.member,
        username: 'abdullah',
        displayName: 'عبدالله'),
    ChatMemberInfo(
        userId: 'friend',
        role: ChatRole.member,
        username: 'sara',
        displayName: 'سارة'),
  ],
  myRole: ChatRole.member,
  seq: 4,
  lastMessageText: 'تمام، نتقابل الساعة ٧',
);

FakeRepository _repo() {
  final DateTime base = DateTime(2026, 12, 24, 4, 40);
  final List<ChatMessage> messages = <ChatMessage>[];
  const List<(String, String)> script = <(String, String)>[
    ('friend', 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
    ('me', 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها'),
    ('friend', 'جامد والله، ألف مبروك'),
    ('me', 'ربنا يكرمك. هتيجي القعدة بكره؟'),
  ];
  for (int i = 0; i < script.length; i++) {
    final (String who, String text) = script[i];
    messages.add(ChatMessage(
      id: 'm$i',
      chatId: 'chat-1',
      seq: i + 1,
      senderId: who,
      content: text,
      createdAt: base.add(Duration(minutes: i)),
    ));
  }
  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
  );
  repo.lastSeen['friend'] = DateTime(2026, 12, 24, 4, 45);
  repo.readCeiling = script.length;
  return repo;
}

Future<void> _shoot(
  WidgetTester tester,
  AppPalette palette,
  String file,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  PaletteStore.current.value = palette;
  tester.view.physicalSize = const Size(412, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: _repo(), me: _me, chat: _chat),
  ));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();

  await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shot: شات باليتة واتساب داكن', (WidgetTester tester) async {
    await _shoot(tester, AppPalette.waDark, 'palette_chat_waDark.png');
  });

  testWidgets('shot: شات باليتة أسود صافي', (WidgetTester tester) async {
    await _shoot(tester, AppPalette.waOled, 'palette_chat_waOled.png');
  });

  testWidgets('shot: شات باليتة إمبراطوري', (WidgetTester tester) async {
    await _shoot(tester, AppPalette.imperialOled, 'palette_chat_imperial.png');
  });

  testWidgets('shot: شات باليتة ذهبي', (WidgetTester tester) async {
    await _shoot(tester, AppPalette.golden, 'palette_chat_golden.png');
  });
}

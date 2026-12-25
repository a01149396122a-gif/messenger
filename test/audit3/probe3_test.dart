import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'amr',
          displayName: 'عمرو',
        ),
      ],
    );

List<ChatMessage> _messages() {
  final yesterday = DateTime(2026, 12, 25, 18, 50);
  final now = DateTime(2026, 12, 25, 22, 23);
  return <ChatMessage>[
    ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: 'إزيك يا عبدالله، أخبار الشغل إيه؟',
      createdAt: yesterday,
    ),
    ChatMessage(
      id: 'm2',
      chatId: 'chat-1',
      seq: 2,
      senderId: 'me',
      content: 'الحمد لله تمام، خلصت الحاجة اللي كنت شغال عليها',
      createdAt: yesterday.add(const Duration(minutes: 1)),
    ),
    ChatMessage(
      id: 'm3',
      chatId: 'chat-1',
      seq: 3,
      senderId: 'friend',
      content: 'هتيجي القعدة النهاردة؟',
      createdAt: now,
    ),
    ChatMessage(
      id: 'm4',
      chatId: 'chat-1',
      seq: 4,
      senderId: 'me',
      content: 'الساعة ٧ في القهوة',
      createdAt: now.add(const Duration(minutes: 1)),
    ),
  ];
}

FakeRepository _repo() {
  final repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{'chat-1': _messages()},
  );
  repo.readCeiling = 4;
  repo.deliveredCeiling = 4;
  return repo;
}

Widget _app(Widget home, {double textScale = 1.0}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (int i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/$name.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('probe3');
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  Future<void> pumpChat(WidgetTester tester,
      {Size size = const Size(320, 568), double textScale = 1.0}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(ChatScreen(repository: _repo(), me: _me, chat: _chat()),
          textScale: textScale),
    );
    await _settle(tester);
  }

  testWidgets('selection empty 320', (WidgetTester tester) async {
    await pumpChat(tester);
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد رسايل'));
    await _settle(tester);
    debugPrint('SELECT_EMPTY=' +
        tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where((s) => s.contains('محدد'))
            .join('|'));
    await _shot(tester, 'chat_select_empty_320');
  });

  testWidgets('attach tooltip long press 320', (WidgetTester tester) async {
    await pumpChat(tester);
    await tester.longPress(find.byTooltip('مرفقات'));
    await _settle(tester);
    debugPrint('TOOLTIPS=' +
        tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where((s) => s == 'مرفقات')
            .length
            .toString());
    await _shot(tester, 'chat_attach_tooltip_320');
  });

  testWidgets('viewer over chat 320', (WidgetTester tester) async {
    await pumpChat(tester);
    final ctx = tester.element(find.byType(ChatScreen));
    final message = _messages().last;
    Navigator.of(ctx).push(MaterialPageRoute<void>(
      builder: (_) => MediaViewer(
        items: <MediaViewerItem>[
          MediaViewerItem(
            path: '${dir.path}/a.jpg',
            message: message,
            senderName: 'عمرو',
          ),
        ],
        resolveFile: (_) async => null,
        onReact: (_, __) async => true,
        onReply: (_) {},
      ),
    ));
    await _settle(tester);
    await _shot(tester, 'viewer_over_chat_320');
  });

  testWidgets('hover desktop 320', (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pumpChat(tester);
    final TestGesture g =
        await tester.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: Offset.zero);
    addTearDown(g.removePointer);
    await g.moveTo(tester.getCenter(find.text('الساعة ٧ في القهوة')));
    await _settle(tester);
    await _shot(tester, 'chat_hover2_320');
  });

  testWidgets('sticker picker 320', (WidgetTester tester) async {
    await pumpChat(tester);
    await tester.tap(find.byTooltip('ملصقات وإيموجي'));
    await _settle(tester);
    await _shot(tester, 'stickers_320');
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// شيب التفاعل لازم يكون straddle على حرف الفقاعة السفلي، وجوه عرضها.
///
/// flutter test test/p27_chip_test.dart
ChatSummary _direct() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 3,
      members: <ChatMemberInfo>[
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'a', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 's', displayName: 'سارة'),
      ],
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('الشيب على حرف الفقاعة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DateTime at = DateTime(2026, 12, 24, 11, 0);
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'friend', content: 'وصلت، تمام', createdAt: at),
        ],
      },
    );
    repo.reactions['m2'] = const ReactionSummary(
      counts: <String, int>{'❤️': 2},
      mine: null,
      reactors: <String, List<String>>{'❤️': <String>['me', 'friend']},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(brightness: Brightness.dark, palette: AppPalette.waDark),
      builder: (BuildContext c, Widget? ch) =>
          Directionality(textDirection: TextDirection.rtl, child: ch!),
      home: ChatScreen(repository: repo, me: repo.me, chat: _direct()),
    ));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    // صندوق الفقاعة المرسوم: أقرب CustomPaint حوالين نص الفقاعة.
    final Finder painted = find
        .ancestor(
          of: find.byType(ChatTextBubble),
          matching: find.byType(CustomPaint),
        )
        .first;
    final Rect bubble = tester.getRect(painted);
    final Rect chip = tester.getRect(find.byType(ChatReactionChips));
    debugPrint('BUBBLE $bubble  CHIP $chip');
    for (final Type t in <Type>[Column, Stack, Padding, Align, Row]) {
      final Finder f = find.ancestor(of: find.byType(ChatReactionChips), matching: find.byType(t));
      final int n = f.evaluate().length;
      for (int i = 0; i < n && i < 3; i++) {
        debugPrint('ANC $t[$i] ${tester.getRect(f.at(i))}');
      }
    }
    // straddle: الشيب بيبدأ جوه الفقاعة وينتهي تحتها.
    expect(chip.top, lessThan(bubble.bottom), reason: 'الشيب كله تحت الفقاعة');
    expect(chip.bottom, greaterThan(bubble.bottom), reason: 'الشيب كله جوه الفقاعة');
    // وجوه عرض الفقاعة (مع هامش الحشوة).
    expect(chip.right, lessThanOrEqualTo(bubble.right),
        reason: 'الشيب طالع بره عرض الفقاعة');
  });
}

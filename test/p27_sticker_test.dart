import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/data/recent_stickers_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// البند ٣٣: الملصق بيتبعت فعلًا واللوحة بتقفل.
///
/// flutter test test/p27_sticker_test.dart
ChatSummary _direct() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 3,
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
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
    );

FakeRepository _repo() => FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            content: 'ابعتلي ملصق',
            createdAt: DateTime(2026, 12, 24, 11, 0),
          ),
        ],
      },
    );

Widget _wrap(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(brightness: Brightness.dark, palette: AppPalette.waDark),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('الملصق بيتبعت واللوحة بتقفل', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo();
    await tester.pumpWidget(
      _wrap(ChatScreen(repository: repo, me: repo.me, chat: _direct())),
    );
    await settle(tester);

    final Finder stickerButton = find.byTooltip('ملصقات وإيموجي');
    expect(stickerButton, findsOneWidget, reason: 'زرار الملصقات مش موجود');
    await tester.tap(stickerButton);
    await settle(tester);
    expect(find.byType(StickerPickerSheet), findsOneWidget,
        reason: 'اللوحة مفتحتش');

    final Finder tiles = find.byWidgetPredicate(
      (Widget w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'),
    );
    expect(tiles, findsWidgets, reason: 'مفيش ملصقات في اللوحة');

    final Element first = tiles.evaluate().first;
    final String firstKey = (first.widget.key! as ValueKey<String>).value;
    await tester.tap(find.byKey(ValueKey<String>(firstKey)), warnIfMissed: false);
    await settle(tester);

    expect(find.byType(StickerPickerSheet), findsNothing,
        reason: 'اللوحة فضلت مفتوحة بعد اختيار ملصق');
    final List<ChatMessage> stickers =
        repo.sent.where((ChatMessage m) => m.type == 'sticker').toList();
    expect(stickers, hasLength(1), reason: 'مفيش ملصق اتبعت للريبو');
    expect(stickers.single.metadata?['path'], isNotEmpty);

    // العقد: الإرسال الناجح بيسجّل الملصق في «الأخيرة». الاختيار لوحده
    // مابيسجّلش (متغطي في sticker_favorites_recent و sticker_panel_audit).
    final recents = await RecentStickersStore().load();
    expect(
      recents.map((item) => item.path),
      contains(stickers.single.metadata?['path']),
      reason: 'الإرسال الناجح ماسجّلش الملصق في الأخيرة',
    );
  });

  testWidgets('إرسال فاشل مابيسجّلش في الأخيرة', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FakeRepository repo = _repo();
    await tester.pumpWidget(
      _wrap(ChatScreen(repository: repo, me: repo.me, chat: _direct())),
    );
    await settle(tester);

    await tester.tap(find.byTooltip('ملصقات وإيموجي'));
    await settle(tester);
    final Finder tiles = find.byWidgetPredicate(
      (Widget w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'),
    );
    expect(tiles, findsWidgets, reason: 'مفيش ملصقات في اللوحة');

    repo.sendError = StateError('network down');
    final Element first = tiles.evaluate().first;
    final String firstKey = (first.widget.key! as ValueKey<String>).value;
    await tester.tap(find.byKey(ValueKey<String>(firstKey)), warnIfMissed: false);
    await settle(tester);

    expect(
      repo.sent.where((ChatMessage m) => m.type == 'sticker'),
      isEmpty,
      reason: 'الملصق اتبعت رغم الفشل',
    );
    final recents = await RecentStickersStore().load();
    expect(recents, isEmpty, reason: 'الإرسال الفاشل سجّل الملصق في الأخيرة');
  });
}

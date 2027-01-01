// «حذف للجميع»: الصف ما يختفيش قبل رد السيرفر.
//
// العيب اللي كان: الصف بيتشال من القايمة قبل النداء. لو الطلب ما وصلش
// (شبكة، جلسة، خطأ في القاعدة) الرسالة تختفي والمستخدم شاف نجاح —
// والسيرفر لسه شايفها، وإعادة الفتح بترجّعها.
//
// بيتشغل بـ: flutter test test/delete_everyone_no_prehide_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _DeleteRepo extends FakeRepository {
  _DeleteRepo({super.chats, super.messages});

  Completer<void>? gate;
  Object? error;
  final List<String> deletedIds = <String>[];

  @override
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('deleteMessage:$messageId');
    final held = gate;
    if (held != null) await held.future;
    final failure = error;
    if (failure != null) throw failure;
    deletedIds.add(messageId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> openChat(WidgetTester tester, FakeRepository repo) async {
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
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapDeleteForEveryone(WidgetTester tester) async {
    await tester.longPress(find.text('هتتحذف').first);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tap(find.byKey(const Key('delete_for_everyone')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  _DeleteRepo repoWithMessage() => _DeleteRepo(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(
              id: 'm1',
              chatId: 'chat-1',
              seq: 1,
              senderId: 'me',
              content: 'هتتحذف',
              createdAt: DateTime.now(),
            ),
          ],
        },
      );

  testWidgets('الصف بيفضل ظاهر لحد ما السيرفر يرد', (tester) async {
    final repo = repoWithMessage();
    repo.gate = Completer<void>();
    await openChat(tester, repo);
    await tapDeleteForEveryone(tester);

    expect(repo.calls.where((String c) => c.startsWith('deleteMessage')),
        hasLength(1));
    expect(find.text('هتتحذف'), findsOneWidget,
        reason: 'الرسالة اختفت قبل رد السيرفر — المستخدم شاف حذف مش مضمون');
    expect(find.text('الرسالة اتحذفت'), findsNothing);

    repo.gate!.complete();
    repo.gate = null;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('تم حذف هذه الرسالة'), findsOneWidget);
  });

  testWidgets('فشل النداء: الرسالة تفضل في مكانها ورسالة الفشل تظهر',
      (tester) async {
    final repo = repoWithMessage();
    repo.error = Exception('network down');
    await openChat(tester, repo);
    await tapDeleteForEveryone(tester);

    expect(find.text('هتتحذف'), findsOneWidget,
        reason: 'الحذف فشل: الرسالة لازم تفضل زي ما هي');
    expect(find.text('تم حذف هذه الرسالة'), findsNothing);
    expect(find.text('حاول تاني'), findsOneWidget);
  });
}

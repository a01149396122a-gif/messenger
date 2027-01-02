// عطل ٢٥٣: «تمييز كل الدردشات كمقروءة» و«تمييز كمقروءة» كانوا بيقولوا إنهم نجحوا والشارة
// والعداد زي ما هما. السبب: الرقم اللي بيتبعت لـmark_read كان `chat.seq` من
// نسخة القايمة، واللي بيبقى أقدم من آخر رسالة — والسيرفر بيحدّ الرقم بسقف
// المحادثة، فالرسالة الأحدث تفضل «غير مقروءة».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary _chat({
  required int listSeq,
  required int lastReadSeq,
  required int unread,
}) =>
    ChatSummary(
      id: 'c1',
      type: ChatType.group,
      title: 'فريق ١',
      myRole: ChatRole.owner,
      seq: listSeq,
      myLastReadSeq: lastReadSeq,
      unreadCount: unread,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة',
      lastMessageAt: DateTime(2026, 12, 26, 12),
    );

/// سيرفر مصغّر: بيحدّ رقم القراءة بسقف المحادثة زي `mark_read` الحقيقي،
/// وبيرجّع الشارة صفر لما الرقم يوصل لآخر رسالة.
class _ServerRepository extends FakeRepository {
  _ServerRepository(this.live);

  final List<ChatSummary> live;
  final List<int> readSeqs = <int>[];

  /// نتيجة `mark_chat_read` (patch_155): ٥٠ = الدالة موجودة وسجّلت السقف،
  /// -١ = مش موجودة على القاعدة (فالكود بيرجع للمسار القديم).
  int rpcResult = -1;

  @override
  Future<int> markChatRead(String chatId) async {
    markChatReadCalls.add(chatId);
    if (rpcResult < 0) return -1;
    final i = live.indexWhere((c) => c.id == chatId);
    if (i == -1) return 0;
    live[i] = live[i].copyWith(unreadCount: 0, myLastReadSeq: serverSeq);
    return rpcResult;
  }

  /// آخر رسالة في المحادثة على السيرفر (أحدث من نسخة القايمة).
  int serverSeq = 50;

  /// true = السيرفر بيقبل النداء ويرجّع ٠ (ما حدّثش صف).
  bool markReadReturnsZero = false;

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) async {
    if (offset >= live.length) return <ChatSummary>[];
    final int end =
        (offset + limit) > live.length ? live.length : offset + limit;
    return live.sublist(offset, end);
  }

  @override
  Future<ChatSummary?> loadChat(String id) async {
    final i = live.indexWhere((c) => c.id == id);
    if (i == -1) return null;
    return live[i].copyWith(seq: serverSeq);
  }

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    readSeqs.add(seq);
    if (markReadReturnsZero) return 0;
    final i = live.indexWhere((c) => c.id == chatId);
    if (i == -1) return 0;
    // السيرفر بيسجّل الرقم زي ما هو (محدود بسقف المحادثة).
    final int capped = seq > serverSeq ? serverSeq : seq;
    if (capped < serverSeq) return capped; // لسه فيه رسالة غير مقروءة
    live[i] = live[i].copyWith(unreadCount: 0, myLastReadSeq: capped);
    return capped;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<_ServerRepository> pumpList(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // نسخة القايمة قديمة: seq ٤٩ وآخر قراءة ٤٩، والرسالة الجديدة عند ٥٠.
    final repo = _ServerRepository(<ChatSummary>[
      _chat(listSeq: 49, lastReadSeq: 49, unread: 1),
    ]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> drainTimers(WidgetTester tester) =>
      tester.pump(const Duration(minutes: 2));

  testWidgets('RPC موجود: «تمييز كل الدردشات كمقروءة» بينادي mark_chat_read وبيشيل الشارة',
      (WidgetTester tester) async {
    final repo = await pumpList(tester)..rpcResult = 50;

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'تمييز كل الدردشات كمقروءة'));
    await tester.pumpAndSettle();

    expect(repo.markChatReadCalls, contains('c1'),
        reason: 'الطريق الصح: السيرفر بيحدّ السقف بنفسه');
    expect(repo.readSeqs, isEmpty,
        reason: 'مفيش رجوع للمسار القديم لما الدالة موجودة');
    expect(find.text('اتعلّمت مقروءة'), findsOneWidget);

    await drainTimers(tester);
  });

  testWidgets('RPC مش موجود: «تمييز كل الدردشات كمقروءة» بيرجع للمسار القديم برقم يغطّي آخر رسالة',
      (WidgetTester tester) async {
    final repo = await pumpList(tester)..rpcResult = -1;

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'تمييز كل الدردشات كمقروءة'));
    await tester.pumpAndSettle();

    expect(repo.markChatReadCalls, contains('c1'));
    expect(repo.readSeqs, contains(50),
        reason: 'الرقم لازم يغطّي آخر رسالة (٥٠) مش نسخة القايمة (٤٩)');
    expect(find.text('اتعلّمت مقروءة'), findsOneWidget);

    await drainTimers(tester);
  });

  testWidgets('لو السيرفر ما سجّلش حاجة: مفيش توست نجاح والشارة بتفضل',
      (WidgetTester tester) async {
    final repo = await pumpList(tester)
      ..rpcResult = -1
      // mark_read بيرجّع ٠ = ما حدّثش صف.
      ..markReadReturnsZero = true;

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'تمييز كل الدردشات كمقروءة'));
    await tester.pumpAndSettle();

    expect(find.text('اتعلّمت مقروءة'), findsNothing,
        reason: 'ما ينفعش نقول نجح والقاعدة ما اتغيّرتش');
    expect(find.text('مش قادر أعلّم كل حاجة مقروءة — جرّب تاني'), findsOneWidget);

    await drainTimers(tester);
  });

  testWidgets('«تمييز كمقروءة» من قايمة المحادثة — RPC موجود',
      (WidgetTester tester) async {
    final repo = await pumpList(tester)..rpcResult = 50;

    // الضغط المطوّل بيختار المحادثة، وشيت الخيارات بيتفتح من ⋮ في الهيدر.
    await tester.longPress(find.text('فريق ١'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    final markRead = find.text('تمييز كمقروءة');
    expect(markRead, findsOneWidget, reason: 'البند لازم يبان في شيت الخيارات');
    await tester.tap(markRead);
    await tester.pumpAndSettle();

    expect(repo.markChatReadCalls, contains('c1'),
        reason: 'نفس المسار: السيرفر بيحدّ السقف بنفسه');
    expect(find.text('اتعلّمت مقروءة'), findsOneWidget);

    await drainTimers(tester);
  });
}

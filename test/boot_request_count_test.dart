// عدد طلبات الشبكة قبل أول رسم للقايمة.
//
// بيتشغل بـ: flutter test test/boot_request_count_test.dart
//
// اللي بيتقاس هنا: الطلبات اللي بتتبعت **قبل** ما صفوف القايمة ترسم. القاعدة
// اللي الباتش بيحققها: أول رسم محتاج طلب واحد بس (`boot_snapshot`)، وأي قراءة
// تانية (المحظورين، الحالات…) تبدأ بعد ما القايمة تكون وصلت.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

ChatSummary row(int i) => ChatSummary(
      id: 'c$i',
      type: ChatType.group,
      title: 'فريق $i',
      myRole: ChatRole.owner,
      seq: i,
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
      lastMessageText: 'آخر رسالة $i',
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
    );

/// ٢٠ محادثة: أكتر من اللي بيدخل الشاشة، فالفوتر (اللي بينادي الصفحة
/// الجاية) ما بيتبنيش — يعني `loadChats` مش هيتسجل في التست من الترقيم.
const int _count = 20;

Future<FakeRepository> pumpList(
  WidgetTester tester, {
  required Completer<void> gate,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final rows = <ChatSummary>[for (var i = 1; i <= _count; i++) row(i)];
  final repo = FakeRepository(chats: rows)
    ..bootSnapshotResult = BootSnapshot(chats: rows, flags: <String, ChatFlags>{})
    ..bootGate = gate;
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(feed: const StatusFeed.empty()),
    ),
  ));
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('قبل وصول اللقطة: طلب واحد بس — مفيش قراءة تانية', (tester) async {
    final gate = Completer<void>();
    final repo = await pumpList(tester, gate: gate);

    // إطار أول: الشاشة اتركّبت واللقطة لسه في السكة.
    await tester.pump();

    expect(repo.calls, contains('bootSnapshot'),
        reason: 'اللقطة هي اللي الشاشة مستنياها');
    expect(repo.calls.where((c) => c.startsWith('loadChats')), isEmpty,
        reason: 'مفيش قراءة قايمة تانية (كانت الخدمة بتقراها بعد أول إطار)');
    expect(repo.calls.where((c) => c.startsWith('loadChatFlags')), isEmpty,
        reason: 'الرايات جوه اللقطة، مش طلب تاني');
    expect(repo.calls, contains('myBlockedIds'),
        reason: 'المحظورين مستقلة عن القايمة: بتتبعت في الموجة الأولى');

    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // ٢٠ صف مش كلهم على الشاشة، فبنتأكد إن فيه صفوف رسمت مش صف بعينه.
    expect(find.textContaining('فريق '), findsWidgets, reason: 'القايمة رسمت');
    expect(repo.calls.where((c) => c == 'myBlockedIds').length, 1,
        reason: 'قراءة واحدة بس — مش في initState وبعد الرسم كمان');
    // مؤقت فحص إذن الإشعارات (٩٠ ثانية) بيتفضّى قبل نهاية التست.
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('اللقطة فشلت: المسار القديم بيرجع القايمة (مفيش كسر)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final rows = <ChatSummary>[for (var i = 1; i <= 3; i++) row(i)];
    final repo = FakeRepository(chats: rows)..bootSnapshotResult = null;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        statusRepository: FakeStatusRepository(feed: const StatusFeed.empty()),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.calls, contains('bootSnapshot'));
    expect(repo.calls.where((c) => c.startsWith('loadChats')), isNotEmpty,
        reason: 'اللقطة مش متاحة: لازم يرجع للنداء القديم');
    expect(find.text('فريق 1'), findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('لقطة أقل من سقفها = القايمة كلها: مفيش طلب صفحة تانية',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // ٣ محادثات، واللقطة سقفها ١٠: مفيش صفحة تانية على السيرفر.
    final rows = <ChatSummary>[for (var i = 1; i <= 3; i++) row(i)];
    final repo = FakeRepository(chats: rows)
      ..bootSnapshotResult = BootSnapshot(chats: rows, flags: <String, ChatFlags>{});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        statusRepository: FakeStatusRepository(feed: const StatusFeed.empty()),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('فريق '), findsWidgets);
    // سقف اللقطة مش سقف الحساب: مفيش تحميل كامل تاني، بس صفحة تكملة واحدة
    // من آخر اللقطة بتحسم إن مفيش صفحات تانية (بترجع فاضية هنا).
    expect(repo.calls.where((c) => c.startsWith('loadChats')),
        <String>['loadChats:3'],
        reason: 'صفحة تكملة واحدة من آخر اللقطة، مش تحميل كامل');
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('لقطة بسقفها (١٠ صفوف): الترقيم لسه شغال', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // ١٠ صفوف = سقف اللقطة: فيه احتمال صفحة تانية، فالترقيم لازم يشتغل.
    final rows = <ChatSummary>[for (var i = 1; i <= 10; i++) row(i)];
    final repo = FakeRepository(chats: rows)
      ..bootSnapshotResult = BootSnapshot(chats: rows, flags: <String, ChatFlags>{});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        statusRepository: FakeStatusRepository(feed: const StatusFeed.empty()),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(repo.calls.where((c) => c.startsWith('loadChats')), isNotEmpty,
        reason: 'اللقطة رجعت سقفها بالظبط: لازم نسأل عن الصفحة اللي بعدها');
    await tester.pump(const Duration(minutes: 2));
  });


  _badgeRegressionTests();
}

/// ريبو بيعدّ قراءات صف المحادثة بعد الرجوع من الشات.
///
/// أول قراءة بترجّع الصف **لسه فيه غير مقروء** (زي الواقع: `mark_read`
/// بيتبعت بعد ٦٠٠ مللي تجميع، والرجوع بيسبقه)، والتانية بعد كده بترجّع
/// الصف مقروء. من غير إعادة القراءة الشارة كانت بتفضل على الشاشة.
class _LateReadRepository extends FakeRepository {
  _LateReadRepository({required super.chats});

  int loadChatCalls = 0;

  /// القراءة وصلت السيرفر خلاص؟ الاختبار بيقلبها بعد أول قراءة بعد الرجوع.
  bool readLanded = false;

  @override
  Future<ChatSummary?> loadChat(String chatId) async {
    loadChatCalls++;
    final ChatSummary? base = await super.loadChat(chatId);
    if (base == null) return null;
    return readLanded ? base.copyWith(unreadCount: 0) : base;
  }


}

void _badgeRegressionTests() {
  testWidgets('الرجوع من شات: الصف بيتقرا تاني لما القراءة تتأخر',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final rows = <ChatSummary>[row(1).copyWith(unreadCount: 1)];
    final repo = _LateReadRepository(chats: rows)
      ..bootSnapshotResult =
          BootSnapshot(chats: rows, flags: <String, ChatFlags>{});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        statusRepository: FakeStatusRepository(feed: const StatusFeed.empty()),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('فريق 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // قراءات الشات نفسه (فتح المحادثة) بتتحسب برضه، فبناخد نقطة البداية
    // لحظة الرجوع بالظبط.
    final before = repo.loadChatCalls;
    // زر الرجوع في شاشة الشات مخصص، فبنقفل الراوت من الـNavigator مباشرة.
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.loadChatCalls, before + 1,
        reason: 'قراءة الصف بعد الرجوع مباشرة');

    // دلوقتي القراءة وصلت السيرفر (كانت لسه في الطريق وقت الرجوع).
    repo.readLanded = true;
    await tester.pump(const Duration(seconds: 2));
    // الرقم مش مثبّت بالظبط: القايمة بقت بتسمع إشارات القراءة/التسليم
    // (`receipts`)، فكل إشارة بتقرا الصف تاني. اللي بيتحرَس هنا إن فيه
    // إعادة قراءة **بعد** ما القراءة وصلت السيرفر — من غيرها الشارة بتفضل.
    expect(repo.loadChatCalls, greaterThanOrEqualTo(before + 2),
        reason: 'الشارة ما كانتش هتختفي من غير إعادة القراءة دي');
    await tester.pump(const Duration(minutes: 2));
  });
}

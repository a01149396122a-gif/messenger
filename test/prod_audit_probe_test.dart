// مسح تأكيد بنود تقرير جاهزية الإنتاج على الكود الحقيقي.
//
// كل تست هنا بيثبت عيب من التقرير (أو بينفيه). اللي بيفشل قبل الإصلاح
// هو العيب المؤكد؛ واللي بيعدّي قبل الإصلاح معناه إن البند مش عيب.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _direct({
  String id = 'c1',
  String uid = 'sara',
  String name = 'سارة',
  String preview = 'تمام، نتقابل الساعة ٧',
  int unread = 0,
  int disappearing = 0,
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
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 10),
      lastSenderId: uid,
      unreadCount: unread,
      disappearingSeconds: disappearing,
    );

/// ريبو بيرمي في بحث الرسايل بس (الدالة `search_messages` مش متطبّقة).
class _HitsFailRepo extends FakeRepository {
  _HitsFailRepo({super.chats});

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    calls.add('searchAllMessages:$query');
    throw Exception('PGRST202: search_messages missing');
  }
}

/// ريبو بيرجّع عدد نتايج رسايل بالسقف بالظبط (٣٠).
class _FullHitsRepo extends FakeRepository {
  _FullHitsRepo({super.chats});

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    calls.add('searchAllMessages:$query');
    return <MessageSearchHit>[
      for (var i = 0; i < limit; i++)
        MessageSearchHit(
          messageId: 'm$i',
          chatId: 'c1',
          chatTitle: 'سارة',
          senderId: 'sara',
          senderName: 'سارة',
          snippet: 'قهوة $i',
          createdAt: DateTime(2026, 12, 20, 12, i % 60),
        ),
    ];
  }
}

Future<void> _pump(
  WidgetTester tester,
  FakeRepository repo, {
  Size size = const Size(360, 780),
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
  ));
  await tester.pumpAndSettle();
}

Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(minutes: 2));

Future<void> _type(WidgetTester tester, String query) async {
  await tester.tap(find.byKey(const Key('chat_search_bar')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, query);
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ── SR-6 ────────────────────────────────────────────────────────────
  testWidgets('SR-6: فشل بحث الرسايل بيبان حتى لو فيه نتايج دردشة',
      (WidgetTester tester) async {
    await _pump(tester, _HitsFailRepo(chats: <ChatSummary>[_direct()]));
    await _type(tester, 'سارة');

    // نتيجة دردشة ظاهرة (الطريق اللي بيخفي الرسالة)
    // عنوان قسم + تاب «الدردشات» في الشريط السفلي.
    expect(find.text('الدردشات'), findsWidgets);
    expect(
      find.textContaining('البحث في الرسايل مش متاح'),
      findsOneWidget,
      reason: 'فشل بحث الرسايل لازم يتقال، مش يختفي ورا نتايج الدردشات',
    );
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  // ── SR-1 ────────────────────────────────────────────────────────────
  testWidgets('SR-1: زرار الرجوع بيقفل البحث مش الشاشة كلها',
      (WidgetTester tester) async {
    final List<MethodCall> platform = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        platform.add(call);
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await _pump(tester, FakeRepository(chats: <ChatSummary>[_direct()]));
    await _type(tester, 'سارة');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(
      platform.where((MethodCall c) => c.method == 'SystemNavigator.pop'),
      isEmpty,
      reason: 'الرجوع في وضع البحث ماقفلش البحث، فخرج من التطبيق',
    );
    expect(find.byType(ChatListScreen), findsOneWidget);
    expect(find.text('Kokly'), findsOneWidget,
        reason: 'الشاشة رجعت لوضع القايمة');
    await _drain(tester);
  });

  // ── SR-1 (تكملة) ────────────────────────────────────────────────────
  testWidgets('SR-1: الرجوع بيلغي التحديد المتعدد مش بيخرج من التطبيق',
      (WidgetTester tester) async {
    final List<MethodCall> platform = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        platform.add(call);
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await _pump(tester, FakeRepository(chats: <ChatSummary>[_direct()]));
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إلغاء التحديد'), findsOneWidget,
        reason: 'الضغطة المطولة فتحت وضع التحديد');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(
      platform.where((MethodCall c) => c.method == 'SystemNavigator.pop'),
      isEmpty,
      reason: 'الرجوع في وضع التحديد ماألغاش التحديد، فخرج من التطبيق',
    );
    expect(find.byTooltip('إلغاء التحديد'), findsNothing);
    expect(find.text('Kokly'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('SR-1: الرجوع بيرجع من الأرشيف للقايمة',
      (WidgetTester tester) async {
    final List<MethodCall> platform = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        platform.add(call);
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    final FakeRepository repo =
        FakeRepository(chats: <ChatSummary>[_direct()]);
    repo.chatFlags['c1'] = ChatFlags(archivedAt: DateTime(2026, 12, 1));
    await _pump(tester, repo);

    await tester.tap(find.byTooltip('المؤرشفة'));
    await tester.pumpAndSettle();
    expect(find.text('المؤرشفة'), findsWidgets);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(
      platform.where((MethodCall c) => c.method == 'SystemNavigator.pop'),
      isEmpty,
    );
    expect(find.text('Kokly'), findsOneWidget);
    await _drain(tester);
  });

  // ── SR-5 ────────────────────────────────────────────────────────────
  testWidgets('SR-5: سقف نتايج الرسايل بيبان للمستخدم',
      (WidgetTester tester) async {
    await _pump(tester, _FullHitsRepo(chats: <ChatSummary>[_direct()]));
    await _type(tester, 'قهوة');

    expect(find.textContaining('٣٠'), findsWidgets,
        reason: 'لما النتايج توصل السقف لازم المستخدم يعرف إن فيه نتايج أقدم');
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  // ── CL-1 ────────────────────────────────────────────────────────────
  testWidgets('CL-1: عنوان الهيدر مش بيتقص على ٣٢٠ مع ٤ أيقونات',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[
      _direct(),
      _direct(id: 'c2', uid: 'mona', name: 'منى'),
    ]);
    await _pump(tester, repo, size: const Size(320, 640));

    // هيدر كامل: أرشيف (لما فيه مؤرشفة) + كاميرا + إعدادات + ⋮
    expect(tester.takeException(), isNull, reason: 'مفيش overflow في الهيدر');
    final Finder title = find.text('Kokly');
    expect(title, findsOneWidget);
    final RenderParagraph p = tester.renderObject<RenderParagraph>(title);
    expect(
      p.size.width + 0.5,
      greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity)),
      reason: 'العنوان مرسوم بعرض أقل من عرضه الطبيعي = بيتقص',
    );
    await _drain(tester);
  });

  // ── CL-6 ────────────────────────────────────────────────────────────
  testWidgets('CL-6: صف محادثة مكتومة وعليها مؤقّت وغير مقروءة على ٣٢٠',
      (WidgetTester tester) async {
    final FakeRepository repo =
        FakeRepository(chats: <ChatSummary>[
      _direct(disappearing: 86400, unread: 12),
    ]);
    repo.chatFlags['c1'] =
        ChatFlags(mutedUntil: DateTime.now().add(const Duration(days: 3)));
    await _pump(tester, repo, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('chat-muted-c1')), findsOneWidget);
    expect(find.byKey(const Key('chat-timer-c1')), findsOneWidget);
    await _drain(tester);
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/design/widgets/chat_list_skeleton.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// حالات قائمة الشات: فاضية، تحميل، خطأ، نص طويل، ٣٢٠ ومقياس ١.٣.
/// الحالات دي مالهاش مرجع في واتساب مفتوح المصدر، فالمكتوب هنا هو
/// عقدنا: كل حالة ليها شكل واضح، ومفيش overflow، والصف بيفضل سطر واحد.

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

enum _Mode { ok, loading, error }

class _StateRepo extends FakeRepository {
  _StateRepo({List<ChatSummary>? chats, this.mode = _Mode.ok})
      : super(me: _me, chats: chats);

  final _Mode mode;
  final Completer<List<ChatSummary>> _pending = Completer<List<ChatSummary>>();
  int loads = 0;

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) {
    loads++;
    switch (mode) {
      case _Mode.loading:
        return _pending.future;
      case _Mode.error:
        return Future<List<ChatSummary>>.error(Exception('offline'));
      case _Mode.ok:
        return super.loadChats(offset: offset, limit: limit);
    }
  }
}

ChatSummary _chat({
  required String id,
  required String name,
  required String preview,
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
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: name,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 1, 10),
      lastSenderId: name,
      unreadCount: unread,
    );

Future<_StateRepo> _pump(
  WidgetTester tester,
  _StateRepo repo, {
  Size size = const Size(412, 915),
  double scale = 1.0,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فاضية: بتقول مفيش محادثات وبتسيب زر المحادثة الجديدة',
      (WidgetTester tester) async {
    await _pump(tester, _StateRepo(chats: const <ChatSummary>[]));
    expect(find.text('مفيش محادثات لسه'), findsOneWidget);
    expect(find.byKey(const Key('new_chat_fab')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('تحميل: هيكل تحميل مش حلقة ولا شاشة فاضية',
      (WidgetTester tester) async {
    await _pump(tester, _StateRepo(mode: _Mode.loading));
    expect(find.byType(ChatListSkeleton), findsOneWidget);
    expect(find.text('مفيش محادثات لسه'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('خطأ: رسالة وزر «جرّب تاني» بيعيد المحاولة فعلاً',
      (WidgetTester tester) async {
    final repo = await _pump(tester, _StateRepo(mode: _Mode.error));
    expect(find.text('جرّب تاني'), findsOneWidget);
    final int before = repo.loads;
    await tester.tap(find.text('جرّب تاني'));
    await tester.pumpAndSettle();
    expect(repo.loads, greaterThan(before),
        reason: 'الزر لازم ينادي loadChats تاني');
    expect(tester.takeException(), isNull);
  });

  testWidgets('اسم ومعاينة طويلين: سطر واحد بقص، والصف ما بيكبرش',
      (WidgetTester tester) async {
    const String longName = 'عبدالرحمن محمد عبدالله السيد الششتاوي';
    const String longPreview =
        'بص، الحاجة اللي كلمتك عليها امبارح محتاجة قرار النهاردة قبل الضهر';
    await _pump(
      tester,
      _StateRepo(chats: <ChatSummary>[
        _chat(id: 'l1', name: longName, preview: longPreview, unread: 128),
      ]),
    );

    final Finder title = find.text(longName);
    final Finder preview = find.text(longPreview);
    expect(title, findsOneWidget);
    expect(preview, findsOneWidget);
    for (final Finder f in <Finder>[title, preview]) {
      final Text t = tester.widget<Text>(f);
      expect(t.maxLines, 1, reason: 'APK: اسم ومعاينة الصف سطر واحد');
      expect(t.overflow, TextOverflow.ellipsis);
    }
    final Size row = tester.getSize(find.ancestor(
      of: title,
      matching: find.byType(Row),
    ).first);
    expect(row.height, lessThanOrEqualTo(76),
        reason: 'سطرين بس جوه ٧٦dp — النص الطويل ما بيكبّرش الصف');
  });

  testWidgets('٣٢٠ ومقياس ١.٣: مفيش overflow', (WidgetTester tester) async {
    await _pump(
      tester,
      _StateRepo(chats: <ChatSummary>[
        _chat(
          id: 'l1',
          name: 'شركة النيل للتجارة والتوريدات العامة المحدودة',
          preview: 'تم إرسال الفاتورة رقم ٤٥٧١ لعام ٢٠٢٦ ومحتاجة مراجعة',
          unread: 3,
        ),
      ]),
      size: const Size(320, 700),
      scale: 1.3,
    );
    expect(tester.takeException(), isNull,
        reason: 'مفيش RenderFlex overflow على ٣٢٠ بتكبير ١.٣');
  });
}

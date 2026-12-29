// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قسم «المفضلة» في تبويب المكالمات: فوق القايمة، فيه الناس المنجّمين،
/// وصف «إضافة إلى المفضلة».
///
/// بيانات محلية صناعية: مخزن مفضلة على mock SharedPreferences، وسجل من
/// repository وهمي، وبدء المكالمة محقون — مفيش شبكة ولا CallService.

class _FakeCallRepository extends CallRepository {
  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      <CallSession>[
        CallSession(
          id: '1',
          chatId: 'chat-uid-sara',
          callerId: 'uid-sara',
          calleeId: 'me',
          status: CallStatus.missed,
          startedAt: DateTime(2026, 12, 28, 19, 52),
        ),
        CallSession(
          id: '2',
          chatId: 'chat-uid-mona',
          callerId: 'me',
          calleeId: 'uid-mona',
          status: CallStatus.ended,
          startedAt: DateTime(2026, 12, 28, 18, 0),
          durationSeconds: 83,
        ),
      ];

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      const <String, String>{'uid-sara': 'سارة', 'uid-mona': 'منى'};
}

Future<CallFavouritesStore> _store(
    WidgetTester tester, List<FavouriteCall> seeded) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = CallFavouritesStore();
  for (final FavouriteCall favourite in seeded) {
    await store.toggle(favourite);
  }
  return store;
}

Future<void> _pump(
  WidgetTester tester, {
  required CallFavouritesStore store,
  void Function(String chatId, String peerId, String name)? startCall,
}) async {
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
    home: CallHistoryScreen(
      repository: _FakeCallRepository(),
      favouritesStore: store,
      notificationsAllowed: () async => true,
      startCall: startCall,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('المفضلة بتظهر فوق القايمة باسم الشخص',
      (WidgetTester tester) async {
    final store = await _store(tester, <FavouriteCall>[
      const FavouriteCall(
          peerId: 'uid-sara', chatId: 'chat-uid-sara', name: 'سارة'),
    ]);
    await _pump(tester, store: store);

    expect(find.byKey(const Key('favourites-section')), findsOneWidget);
    expect(find.text('المفضلة'), findsOneWidget);
    expect(find.byKey(const Key('favourite-tile-uid-sara')), findsOneWidget);

    // فوق القايمة: القسم أعلى من شرائح الفلتر وأول صف.
    final double sectionBottom =
        tester.getRect(find.byKey(const Key('favourites-section'))).bottom;
    expect(sectionBottom, lessThanOrEqualTo(tester.getRect(find.text('الكل')).top));
  });

  testWidgets('من غير مفضلة: مفيش قسم ولا صف إضافة', (WidgetTester tester) async {
    final store = await _store(tester, <FavouriteCall>[]);
    await _pump(tester, store: store);

    expect(find.byKey(const Key('favourites-section')), findsNothing);
    expect(find.text('المفضلة'), findsNothing);
    expect(find.text('إضافة إلى المفضلة'), findsNothing);
    // السجل نفسه زي ما هو.
    expect(find.text('سارة'), findsWidgets);
  });

  testWidgets('الضغط على مفضّل بيبدأ مكالمة بيه',
      (WidgetTester tester) async {
    final store = await _store(tester, <FavouriteCall>[
      const FavouriteCall(
          peerId: 'uid-sara', chatId: 'chat-uid-sara', name: 'سارة'),
    ]);
    String? calledPeer;
    String? calledChat;
    await _pump(
      tester,
      store: store,
      startCall: (String chatId, String peerId, String name) {
        calledChat = chatId;
        calledPeer = peerId;
      },
    );

    await tester.tap(find.byKey(const Key('favourite-tile-uid-sara')));
    await tester.pumpAndSettle();

    expect(calledPeer, 'uid-sara');
    expect(calledChat, 'chat-uid-sara');
  });

  testWidgets('«إضافة إلى المفضلة» بتضيف شخص من السجل',
      (WidgetTester tester) async {
    final store = await _store(tester, <FavouriteCall>[
      const FavouriteCall(
          peerId: 'uid-sara', chatId: 'chat-uid-sara', name: 'سارة'),
    ]);
    await _pump(tester, store: store);

    // منى في السجل ومش في المفضلة.
    expect(find.byKey(const Key('favourite-tile-uid-mona')), findsNothing);

    await tester.tap(find.byKey(const Key('add-favourite-row')));
    await tester.pumpAndSettle();

    // الشيت بيعرض الناس اللي في السجل.
    expect(find.text('إضافة إلى المفضلة'), findsWidgets);
    await tester.tap(find.text('منى').last);
    await tester.pumpAndSettle();

    // بقت في المفضلة، في المخزن وفي القسم.
    final saved = await store.load();
    expect(saved.map((FavouriteCall f) => f.peerId), contains('uid-mona'));
    expect(find.byKey(const Key('favourite-tile-uid-mona')), findsOneWidget);
  });

  testWidgets('شخص مفضّل أصلاً مش بيتضاف مرتين',
      (WidgetTester tester) async {
    final store = await _store(tester, <FavouriteCall>[
      const FavouriteCall(
          peerId: 'uid-sara', chatId: 'chat-uid-sara', name: 'سارة'),
    ]);
    await _pump(tester, store: store);

    await tester.tap(find.byKey(const Key('add-favourite-row')));
    await tester.pumpAndSettle();
    // سارة معلّمة بعلامة صح في الشيت، والضغط عليها مابيضيفش نسخة تانية.
    await tester.tap(find.text('سارة').last);
    await tester.pumpAndSettle();

    final saved = await store.load();
    expect(saved.where((FavouriteCall f) => f.peerId == 'uid-sara').length, 1);
  });
}

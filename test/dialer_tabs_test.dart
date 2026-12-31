// تابات شاشة المكالمة الجديدة (عيوب سكرين ٢٩ ديسمبر — البند ٤):
// «المفتاح» · «الأحدث» · «جهات الاتصال» جوّه نفس الشاشة، والمحتوى
// معاد استخدامه من الشاشتين الموجودتين، والبناء كسول.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends CallRepository {
  _Repo(this.calls);
  final List<CallSession> calls;
  int asked = 0;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async {
    asked++;
    return calls;
  }

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'peer-1': 'سارة', 'peer-2': 'منى'};
}

CallSession _call(String id, String peer, CallStatus status) => CallSession(
      id: id,
      chatId: 'chat-$peer',
      callerId: 'me',
      calleeId: peer,
      status: status,
      startedAt: DateTime(2026, 12, 29, 13, 0),
    );

Future<void> _pump(
  WidgetTester tester, {
  CallRepository? repo,
  ContactsStore? contacts,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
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
    home: CallDialerScreen(historyRepository: repo, contacts: contacts),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('التابات التلاتة ظاهرة والتبديل بينهم شغال',
      (WidgetTester tester) async {
    final repo = _Repo(<CallSession>[_call('c1', 'peer-1', CallStatus.ended)]);
    await _pump(tester, repo: repo);

    for (final String label in <String>[
      'المفتاح',
      'الأحدث',
      'جهات الاتصال'
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'تاب «$label» مش ظاهر');
    }

    // البداية على المفتاح: اللوحة ظاهرة.
    expect(find.byKey(const Key('dial-key-1')), findsOneWidget);

    await tester.tap(find.text('الأحدث'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsWidgets, reason: 'سجل المكالمات مش ظاهر في التاب');
    expect(find.byKey(const Key('dial-key-1')), findsNothing);

    await tester.tap(find.text('المفتاح'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dial-key-1')), findsOneWidget);
  });

  testWidgets('سجل المكالمات ما بيتحمّلش قبل ما التاب يتفتح',
      (WidgetTester tester) async {
    final repo = _Repo(<CallSession>[_call('c1', 'peer-1', CallStatus.ended)]);
    await _pump(tester, repo: repo);
    expect(repo.asked, 0, reason: 'التاب المقفول عمل استعلام من غير ما يتفتح');
    await tester.tap(find.text('الأحدث'));
    await tester.pumpAndSettle();
    expect(repo.asked, greaterThan(0));
  });

  testWidgets('البحث جوّه تاب الأحدث بيصفّي السجل',
      (WidgetTester tester) async {
    final repo = _Repo(<CallSession>[
      _call('c1', 'peer-1', CallStatus.ended),
      _call('c2', 'peer-2', CallStatus.missed),
    ]);
    await _pump(tester, repo: repo);
    await tester.tap(find.text('الأحدث'));
    await tester.pumpAndSettle();
    expect(find.text('منى'), findsWidgets);

    await tester.enterText(
        find.descendant(
            of: find.byKey(const Key('embedded-history-search')),
            matching: find.byType(TextField)),
        'سارة');
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsWidgets);
    expect(find.text('منى'), findsNothing, reason: 'البحث ما صفّاش السجل');
  });

  testWidgets('تاب جهات الاتصال بيعرض دفتر الجهات', (WidgetTester tester) async {
    final store = ContactsStore();
    await store.add(const AppContact(
        id: 'a', name: 'خالد', phone: '+201000000009'));
    await _pump(tester, contacts: store);
    await tester.tap(find.text('جهات الاتصال'));
    await tester.pumpAndSettle();
    expect(find.text('خالد'), findsWidgets, reason: 'دفتر الجهات مش ظاهر في التاب');
  });

  testWidgets('سجل المكالمات لوحده لسه فيه هيدر وشغال',
      (WidgetTester tester) async {
    final repo = _Repo(<CallSession>[_call('c1', 'peer-1', CallStatus.ended)]);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: CallHistoryScreen(repository: repo),
    ));
    await tester.pumpAndSettle();
    expect(find.text('سجل المكالمات'), findsOneWidget,
        reason: 'هيدر الشاشة المستقلة اختفى');
    expect(find.text('سارة'), findsWidgets, reason: 'السجل المستقل ما عرضش');
  });
}

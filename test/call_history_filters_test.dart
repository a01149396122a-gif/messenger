import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شرائح فلتر سجل المكالمات (الكل / الفائتة / الصادرة) من الـAPK:
/// الفلتر بيشتغل على اللي اتحمّل، و«مفيش نتايج للفلتر» حالة مختلفة عن
/// «مفيش سجل» — والحالة الفاضية للسجل ليها إجراء.
class _Repo extends CallRepository {
  _Repo(this.calls);
  final List<CallSession> calls;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'sara': 'سارة', 'mona': 'منى'};
}

CallSession _call(String id, CallStatus status, {String caller = 'sara'}) =>
    CallSession(
      id: id,
      chatId: 'chat-$id',
      callerId: caller,
      calleeId: caller == 'me' ? 'sara' : 'me',
      status: status,
      startedAt: DateTime(2026, 12, 24, 2, 0),
      durationSeconds: status == CallStatus.ended ? 83 : null,
    );

Future<void> _pump(WidgetTester tester, List<CallSession> calls) async {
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
    home: CallHistoryScreen(repository: _Repo(calls)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  final List<CallSession> mixed = <CallSession>[
    _call('1', CallStatus.missed),
    _call('2', CallStatus.ended, caller: 'me'),
    _call('3', CallStatus.ended),
  ];

  testWidgets('الشرائح موجودة: الكل/الفائتة/الصادرة', (WidgetTester tester) async {
    await _pump(tester, mixed);
    expect(find.text('الكل'), findsOneWidget);
    expect(find.text('الفائتة'), findsOneWidget);
    expect(find.text('الصادرة'), findsOneWidget);
  });

  testWidgets('الفائتة بتخفّي الصادرة والواردة', (WidgetTester tester) async {
    await _pump(tester, mixed);
    expect(find.textContaining('·'), findsNWidgets(3), reason: '٣ صفوف');
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget,
        reason: 'مكالمة فائتة واحدة بس');
    expect(find.textContaining('فائتة'), findsWidgets);
  });

  testWidgets('الصادرة بتعرض اللي أنا بدأته بس', (WidgetTester tester) async {
    await _pump(tester, mixed);
    await tester.tap(find.text('الصادرة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget);
    expect(find.byIcon(Icons.call_made), findsOneWidget);
  });

  testWidgets('فلتر من غير نتايج ≠ سجل فاضي، و«مسح الفلتر» بيرجّع الكل',
      (WidgetTester tester) async {
    await _pump(tester, <CallSession>[_call('1', CallStatus.ended)]);
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش مكالمات فائتة'), findsOneWidget);
    expect(find.text('مفيش مكالمات لسه'), findsNothing,
        reason: 'السجل مش فاضي — الفلتر هو اللي فاضي');
    await tester.tap(find.text('مسح الفلتر'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget);
  });

  testWidgets('صف «محدش رد» بتاعي أنا بيظهر في الفائتة', (WidgetTester tester) async {
    // الفائتة مش بس اللي جاتلي: صف status=missed من أي ناحية بيظهر هنا.
    // قبل كده كان بيتخفي على جهاز المتصل، والفلتر يبان فاضي والسجل فيه
    // مكالمة فائتة.
    await _pump(tester, <CallSession>[
      CallSession(
        id: 'x',
        chatId: 'chat-x',
        callerId: 'me',
        calleeId: 'sara',
        status: CallStatus.missed,
        startedAt: DateTime(2026, 12, 24, 2, 0),
        endReason: 'no_answer',
      ),
    ]);
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش مكالمات فائتة'), findsNothing);
    expect(find.textContaining('بدون رد'), findsWidgets);
  });

  testWidgets('المكالمة اللي أنا لغيتها مش «فائتة»', (WidgetTester tester) async {
    await _pump(tester, <CallSession>[
      CallSession(
        id: 'y',
        chatId: 'chat-y',
        callerId: 'me',
        calleeId: 'sara',
        status: CallStatus.missed,
        startedAt: DateTime(2026, 12, 24, 2, 0),
        endReason: 'canceled',
      ),
    ]);
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش مكالمات فائتة'), findsOneWidget);
  });

  testWidgets('السجل الفاضي ليه إجراء', (WidgetTester tester) async {
    await _pump(tester, const <CallSession>[]);
    expect(find.text('مفيش مكالمات لسه'), findsOneWidget);
    expect(find.text('مكالمة جديدة'), findsOneWidget);
    expect(find.text('الكل'), findsNothing, reason: 'مفيش شرائح على سجل فاضي');
  });
}

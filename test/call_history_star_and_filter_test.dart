import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حراسة عيبين في سجل المكالمات:
///
/// ٥) شرائح «الفائتة/الصادرة» كانت بتعرض نفس الصفوف لما كل المكالمات صادرة:
///    «الفائتة» كانت بتقرا الحالة بس، والمكالمة اللي أنا بدأتها ولغيتها
///    حالتها missed — فبتدخل في الفلترين والقايمة ما بتتغيّرش.
/// ٦) النجمة كانت مفتاحها جهة الاتصال، فنجمة واحدة على مكالمة كانت بتنجّم
///    كل صفوف نفس الشخص (في سجل محادثة واحدة: الأربع كلهم).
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

CallSession _call(
  String id,
  CallStatus status, {
  String caller = 'sara',
  String? reason,
}) =>
    CallSession(
      id: id,
      chatId: 'chat-$caller',
      callerId: caller,
      calleeId: caller == 'me' ? 'sara' : 'me',
      status: status,
      startedAt: DateTime(2026, 12, 24, 2, 0),
      endReason: reason,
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
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('«الفائتة» بتعرض الواردة اللي ما اتردّش عليها بس', (tester) async {
    final calls = <CallSession>[
      // أنا بدأتها ولغيتها: مش فائتة عندي.
      _call('1', CallStatus.missed, caller: 'me', reason: 'canceled'),
      // جاتلي وما اتردّش عليها: دي الفائتة.
      _call('2', CallStatus.missed),
      // صادرة خلصت.
      _call('3', CallStatus.ended, caller: 'me'),
      // واردة اتردّ عليها.
      _call('4', CallStatus.ended),
    ];
    await _pump(tester, calls);
    expect(find.textContaining('·'), findsNWidgets(4), reason: '٤ صفوف في «الكل»');

    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget,
        reason: 'مكالمة واردة واحدة فائتة، مش كل الصادر');
  });

  testWidgets('«الصادرة» بتعرض اللي أنا بدأته بس', (tester) async {
    await _pump(tester, <CallSession>[
      _call('1', CallStatus.missed, caller: 'me', reason: 'canceled'),
      _call('2', CallStatus.missed),
      _call('3', CallStatus.ended, caller: 'me'),
      _call('4', CallStatus.ended),
    ]);
    await tester.tap(find.text('الصادرة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsNWidgets(2));
    expect(find.byIcon(Icons.call_made), findsNWidgets(2));
  });

  testWidgets('النجمة على مكالمة واحدة مش بتنجّم صفوف نفس الشخص', (tester) async {
    // أربع مكالمات مع نفس الشخص — زي سجل المكالمات اللي جوّه محادثة واحدة.
    await _pump(tester, <CallSession>[
      _call('1', CallStatus.ended),
      _call('2', CallStatus.ended, caller: 'me'),
      _call('3', CallStatus.missed),
      _call('4', CallStatus.ended, caller: 'me'),
    ]);
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(4));

    await tester.tap(find.byTooltip('ضيف للمفضلة').first);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.star_rounded), findsOneWidget,
        reason: 'نجمة واحدة بس — اللي اتضغطت');
    expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(3));
  });
}

// حذف مدخل من سجل المكالمات عند صاحبه بس.
//
// `hide_call_for_me` بقت لايف على القاعدة، و`CallRepository.hideCallForMe`
// موجودة — بس مفيش زرار في الشاشة بيوصلها. التست ده بيقيس اللي المستخدم
// بيعمله فعلًا: يفتح تفاصيل المكالمة، يدوس «حذف من السجل»، الصف يختفي،
// والنداء يروح للقاعدة بمعرّف المكالمة الصح.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends CallRepository {
  _Repo(this.calls);

  final List<CallSession> calls;
  final List<String> hidden = <String>[];

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      List<CallSession>.of(calls);

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'sara': 'سارة'};

  @override
  Future<void> hideCallForMe(String callId) async {
    hidden.add(callId);
    calls.removeWhere((CallSession c) => c.id == callId);
  }
}

class _FailingRepo extends _Repo {
  _FailingRepo(super.calls);

  @override
  Future<void> hideCallForMe(String callId) async {
    hidden.add(callId);
    throw StateError('network down');
  }
}

CallSession _call({String id = 'c1', String caller = 'sara'}) => CallSession(
      id: id,
      chatId: 'chat-$id',
      callerId: caller,
      calleeId: caller == 'me' ? 'sara' : 'me',
      status: CallStatus.missed,
      startedAt: DateTime(2026, 12, 24, 2, 0),
    );

Future<void> _pump(WidgetTester tester, CallRepository repo) async {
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
    home: CallHistoryScreen(repository: repo),
  ));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('«حذف من السجل» بيخفي المدخل عند المستخدم وبيشيله من الشاشة',
      (WidgetTester tester) async {
    final _Repo repo = _Repo(<CallSession>[_call()]);
    await _pump(tester, repo);

    expect(find.text('سارة'), findsWidgets, reason: 'المدخل مش ظاهر أصلًا');

    await tester.tap(find.text('سارة').first);
    await tester.pumpAndSettle();
    expect(find.text('حذف من السجل'), findsOneWidget,
        reason: 'مفيش زرار حذف في تفاصيل المكالمة');

    await tester.tap(find.text('حذف من السجل'));
    await tester.pumpAndSettle();

    expect(repo.hidden, <String>['c1'],
        reason: 'النداء مش راح للقاعدة بمعرّف المكالمة');
    expect(find.text('اتشال من السجل'), findsOneWidget);
    expect(find.text('سارة'), findsNothing,
        reason: 'الصف لسه ظاهر بعد الحذف');
  });

  testWidgets('فشل الحذف: الصف بيفضل ظاهر ورسالة فشل بتظهر',
      (WidgetTester tester) async {
    final _FailingRepo repo = _FailingRepo(<CallSession>[_call()]);
    await _pump(tester, repo);

    await tester.tap(find.text('سارة').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف من السجل'));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أحذف المدخل — جرّب تاني'), findsOneWidget);
    expect(find.text('سارة'), findsWidgets,
        reason: 'الصف اتشال رغم إن الحذف فشل');
  });

  // طريقة واتساب: ضغط مطوّل على صف المكالمة → تأكيد → حذف. ده المسار اللي
  // عبدالله هيجرّبه، فلازم يشتغل من غير ما يفتح شاشة التفاصيل.
  testWidgets('ضغط مطوّل على الصف بيفتح تأكيد الحذف وبيحذف',
      (WidgetTester tester) async {
    final _Repo repo = _Repo(<CallSession>[_call()]);
    await _pump(tester, repo);

    await tester.longPress(find.text('سارة').first);
    await tester.pumpAndSettle();
    expect(find.text('تحذف المكالمة من السجل؟'), findsOneWidget,
        reason: 'الضغط المطوّل ما فتحش تأكيد الحذف');

    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    expect(repo.hidden, <String>['c1']);
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('إلغاء في تأكيد الحذف بيسيب المدخل زي ما هو',
      (WidgetTester tester) async {
    final _Repo repo = _Repo(<CallSession>[_call()]);
    await _pump(tester, repo);

    await tester.longPress(find.text('سارة').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    expect(repo.hidden, isEmpty, reason: 'الحذف اتنفّذ رغم الإلغاء');
    expect(find.text('سارة'), findsWidgets);
  });
}

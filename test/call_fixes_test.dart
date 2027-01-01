import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_dialpad.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تستات الإصلاحات الخمسة اللي طلعت من فحص المكالمات. كل واحد بيفشل قبل
/// الإصلاح وبينجح بعده.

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
      <String, String>{'sara': 'سارة'};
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

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(child));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('F1 زرار الاتصال معطّل والرقم فاضي', (WidgetTester tester) async {
    await _pump(tester, const CallDialerScreen());
    final Finder call = find.bySemanticsLabel('اتصل');
    final InkWell ink = tester.widget<InkWell>(
        find.descendant(of: call, matching: find.byType(InkWell)));
    expect(ink.onTap, isNull, reason: 'معطّل لحد أول رقم');
    await tester.tap(find.text('5'));
    await tester.pump();
    final InkWell after = tester.widget<InkWell>(
        find.descendant(of: call, matching: find.byType(InkWell)));
    expect(after.onTap, isNotNull, reason: 'بيقى فعّال بعد أول رقم');
  });

  testWidgets('F2 صف السجل بيفتح تفاصيل المكالمة مش اتصال',
      (WidgetTester tester) async {
    await _pump(
        tester,
        CallHistoryScreen(
            repository: _Repo(<CallSession>[_call('1', CallStatus.ended)])));
    await tester.tap(find.textContaining('·').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تفاصيل المكالمة'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'مفيش محاولة اتصال');
  });

  testWidgets('F3 الكتم معطّل من غير تراك صوت', (WidgetTester tester) async {
    bool muted = false;
    await _pump(
        tester,
        CallView(
          state: const CallUiState(
            phase: CallPhase.active,
            peerName: 'سارة',
            duration: Duration(seconds: 5),
          ),
          audioReady: false,
          onAccept: () {},
          onDecline: () {},
          onHangUp: () {},
          onMute: () => muted = true,
          onSpeaker: () {},
          onRetry: () {},
          onOpenSettings: () {},
          onClose: () {},
        ));
    // قرار متعمد (٣١ ديسمبر): الزرار **مش** بيتقفل قبل جهوزية التراك.
    // الضغط بيوصل لـ`CallService.toggleMute` اللي بيقول للمستخدم بالحرف
    // «المايك مش شغال في المكالمة دي — دوس جرّب المايك تاني»، والزرار اللي
    // بيقوله موجود فعلًا في نفس الشاشة. زرار مقفول من غير سبب أوضح بصريًا
    // وأسوأ من زرار بيشرح — وميترجعش للسلوك القديم بالغلط.
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    expect(muted, isTrue,
        reason: 'الضغطة بتوصل للخدمة اللي بتشرح السبب، مش بتضيع');
  });

  testWidgets('F4 باد جوّه المكالمة بيفتح وبياخد أرقام',
      (WidgetTester tester) async {
    await _pump(
        tester,
        CallView(
          state: const CallUiState(
            phase: CallPhase.active,
            peerName: 'سارة',
            duration: Duration(seconds: 5),
          ),
          onAccept: () {},
          onDecline: () {},
          onHangUp: () {},
          onMute: () {},
          onSpeaker: () {},
          onRetry: () {},
          onOpenSettings: () {},
          onClose: () {},
        ));
    expect(find.byIcon(Icons.dialpad_rounded), findsOneWidget,
        reason: 'واتساب عنده زرار باد في المكالمة');
    await tester.tap(find.byIcon(Icons.dialpad_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('incall-dialpad')), findsOneWidget);
    expect(find.byKey(const Key('incall-dialpad')), findsOneWidget);
    for (final String k in <String>['1','2','3','4','5','6','7','8','9','*','0','#']) {
      expect(
          find.descendant(
              of: find.byKey(const Key('incall-dialpad')),
              matching: find.text(k)),
          findsOneWidget,
          reason: 'المفتاح $k في لوحة المكالمة');
    }
  });

  testWidgets('F5 السجل الفاضي: «مكالمة جديدة» بتفتح الدايلر',
      (WidgetTester tester) async {
    await _pump(tester,
        CallHistoryScreen(repository: _Repo(const <CallSession>[])));
    expect(find.text('مكالمة جديدة'), findsOneWidget);
    await tester.tap(find.text('مكالمة جديدة'));
    await tester.pumpAndSettle();
    expect(find.byType(CallDialerScreen), findsOneWidget);
  });

  testWidgets('F4b لوحة المكالمة: الضغط بيسجّل الرقم وبيبعت النغمة',
      (WidgetTester tester) async {
    final List<String> sent = <String>[];
    await _pump(
        tester,
        Scaffold(
          body: InCallDialpad(onDigit: (String d) {
            sent.add(d);
            return true;
          }),
        ));
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    expect(sent, <String>['5'], reason: 'النغمة اتبعتت');
    expect(
      tester.widget<Text>(find.byKey(const Key('incall-dialpad-display'))).data,
      '5',
    );
  });
}

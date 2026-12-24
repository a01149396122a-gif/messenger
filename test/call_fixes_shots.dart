import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends CallRepository {
  _Repo(this.calls);
  final List<CallSession> calls;
  @override
  String? get myUid => 'me';
  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async => calls;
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

Future<void> _start(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(child));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _shot(WidgetTester tester, String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/qa/$name.png'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('بعد: الدايلر والزرار معطّل', (WidgetTester tester) async {
    await _start(tester, const CallDialerScreen());
    await _shot(tester, 'fix_dialer_empty');
  });

  testWidgets('بعد: تفاصيل المكالمة', (WidgetTester tester) async {
    await _start(
        tester,
        CallHistoryScreen(
            repository: _Repo(<CallSession>[_call('1', CallStatus.missed)])));
    await tester.tap(find.textContaining('·').first);
    await tester.pumpAndSettle();
    await _shot(tester, 'fix_call_details');
  });

  testWidgets('بعد: باد جوّه المكالمة', (WidgetTester tester) async {
    await _start(
        tester,
        CallView(
          state: const CallUiState(
            phase: CallPhase.active,
            peerName: 'سارة',
            duration: Duration(seconds: 65),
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
    await _shot(tester, 'fix_call_active');
    await tester.tap(find.byIcon(Icons.dialpad_rounded));
    await tester.pumpAndSettle();
    await _shot(tester, 'fix_call_dialpad');
  });

  testWidgets('بعد: السجل الفاضي', (WidgetTester tester) async {
    await _start(tester,
        CallHistoryScreen(repository: _Repo(const <CallSession>[])));
    await _shot(tester, 'fix_history_empty');
  });
}

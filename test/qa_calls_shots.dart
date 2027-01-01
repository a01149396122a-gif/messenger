import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_favourites_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/call_ringtone_screen.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

Future<void> _shoot(WidgetTester tester, Widget child, String name) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(child));
  // شاشة المكالمة فيها نبض مستمر فـpumpAndSettle مش بيرجع أبدًا.
  await tester.pump(const Duration(milliseconds: 300));
  await expectLater(find.byType(MaterialApp),
      matchesGoldenFile('shots/qa/$name.png'));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('shot: الدايلر', (WidgetTester tester) async {
    await _shoot(tester, const CallDialerScreen(), 'dialer');
  });

  testWidgets('shot: سجل المكالمات', (WidgetTester tester) async {
    await _shoot(
        tester,
        CallHistoryScreen(
            repository: _Repo(<CallSession>[
          _call('1', CallStatus.missed),
          _call('2', CallStatus.ended, caller: 'me'),
          _call('3', CallStatus.ended),
        ])),
        'call_history');
  });

  testWidgets('shot: المفضلة', (WidgetTester tester) async {
    final store = CallFavouritesStore();
    await store.toggle(
        const FavouriteCall(peerId: 'sara', chatId: 'c1', name: 'سارة'));
    await _shoot(tester, CallFavouritesScreen(store: store), 'favourites');
  });

  testWidgets('shot: نغمة الرنين', (WidgetTester tester) async {
    await _shoot(tester, const CallRingtoneScreen(), 'ringtone');
  });

  testWidgets('shot: مكالمة جارية', (WidgetTester tester) async {
    await _shoot(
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
        ),
        'call_active');
  });

  testWidgets('shot: مكالمة واردة', (WidgetTester tester) async {
    await _shoot(
        tester,
        CallView(
          state: const CallUiState(
            phase: CallPhase.incoming,
            peerName: 'سارة',
            note: 'مكالمة صوتية واردة',
          ),
          onAccept: () {},
          onDecline: () {},
          onHangUp: () {},
          onMute: () {},
          onSpeaker: () {},
          onRetry: () {},
          onOpenSettings: () {},
          onClose: () {},
        ),
        'call_incoming');
  });
}

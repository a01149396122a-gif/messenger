@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات سجل المكالمات: ٤١٢ داكن، بأربع حالات اتجاه (صادر/وارد/فايتة/مرفوضة).
///   flutter test test/wa_calls_shots_test.dart --update-goldens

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
      <String, String>{
        'sara': 'سارة',
        'mona': 'منى',
        'khaled': 'خالد',
        'tarek': 'طارق',
      };
}

CallSession _call({
  required String id,
  required String peer,
  required String caller,
  required CallStatus status,
  required int minutesAgo,
  int? duration,
}) =>
    CallSession(
      id: id,
      chatId: 'chat-$id',
      callerId: caller,
      calleeId: peer,
      status: status,
      startedAt: DateTime(2026, 12, 24, 2, 0).subtract(Duration(minutes: minutesAgo)),
      endedAt: duration == null
          ? null
          : DateTime(2026, 12, 24, 2, 0)
              .subtract(Duration(minutes: minutesAgo))
              .add(Duration(seconds: duration)),
      durationSeconds: duration,
    );

List<CallSession> _calls() => <CallSession>[
      _call(
          id: 'c1',
          peer: 'sara',
          caller: 'me',
          status: CallStatus.ended,
          minutesAgo: 3,
          duration: 245),
      _call(
          id: 'c2',
          peer: 'mona',
          caller: 'mona',
          status: CallStatus.ended,
          minutesAgo: 40,
          duration: 65),
      _call(
          id: 'c3',
          peer: 'khaled',
          caller: 'khaled',
          status: CallStatus.missed,
          minutesAgo: 120),
      _call(
          id: 'c4',
          peer: 'tarek',
          caller: 'me',
          status: CallStatus.declined,
          minutesAgo: 60 * 26),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('سجل المكالمات ٤١٢', (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: CallHistoryScreen(repository: _Repo(_calls())),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/wa_calls_412.png'));
  });

  testWidgets('سجل المكالمات ٣٦٠', (t) async {
    // ٣٦٠dp أضيق عرض مدعوم: الحالة اللي الوقت فيها كان بيختفي.
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: CallHistoryScreen(repository: _Repo(_calls())),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/wa_calls_360.png'));
  });
}

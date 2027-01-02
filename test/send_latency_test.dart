// قياس مسار الإرسال بالأرقام: من الدوسة على الإرسال لحد الفقاعة، ومنها
// لحد التأكيد، وعدد النداءات اللي على المسار.
//
// ليه الاختبار ده: «الإرسال بطيء» جملة إحساس. الأرقام هي اللي تثبت إن
// الفقاعة بتظهر في نفس الفريم، والـack بيستنى نداء واحد بس.
//
// بيتشغل بـ: flutter test test/send_latency_test.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/perf_log.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<Map<String, int>> _perf() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('perf_v1');
  if (raw == null || raw.isEmpty) return <String, int>{};
  final list = jsonDecode(raw) as List<dynamic>;
  final out = <String, int>{};
  for (final item in list) {
    if (item is Map && item['name'] is String && item['ms'] is num) {
      out[item['name'] as String] = (item['ms'] as num).toInt();
    }
  }
  return out;
}

ChatMessage _old(int seq) => message(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      content: 'رسالة قديمة $seq',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('قياس الإرسال: الفقاعة قبل السيرفر، والتيك بعد نداء واحد',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [for (var i = 1; i <= 60; i++) _old(i)],
      },
    );
    // السيرفر مقفول: أي حاجة بتظهر قبل ما نفتحه هي مسار الفقاعة المحلي.
    repo.sendGate = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'قياس الإرسال');
    await tester.pump();
    final int callsBefore = repo.calls.length;

    // من الدوسة لحد أول فريم فيه الفقاعة.
    final Stopwatch tap = Stopwatch()..start();
    await tester.tap(find.byIcon(Icons.send_rounded));
    int frames = 0;
    while (frames < 12 && find.text('قياس الإرسال').evaluate().isEmpty) {
      await tester.pump(const Duration(milliseconds: 16));
      frames++;
    }
    final int bubbleMs = tap.elapsedMilliseconds;
    final bool visible = find.text('قياس الإرسال').evaluate().isNotEmpty;
    final int sendCalls =
        repo.calls.where((c) => c.startsWith('sendMessage')).length;
    final int callsOnPath = repo.calls.length - callsBefore;
    // ignore: avoid_print
    print('PERF_SEND bubble_frames=$frames bubble_wall_ms=$bubbleMs '
        'visible=$visible send_calls=$sendCalls calls_on_path=$callsOnPath '
        'clock_ticks=${find.byIcon(Icons.schedule_rounded).evaluate().length}');

    // فتح السيرفر: التأكيد بيدخل في أول فريمين بعده.
    final Stopwatch ack = Stopwatch()..start();
    repo.sendGate!.complete();
    await tester.pump();
    await tester.pump();
    final int ackMs = ack.elapsedMilliseconds;
    // التيك في الشات بيترسم بـTickMark (مش أيقونة Material)، والساعة
    // بـschedule_rounded. بعد التأكيد لازم الساعة تختفي و✓ تظهر.
    final int done = find.byType(TickMark).evaluate().length;
    final int clocksAfter = find.byIcon(Icons.schedule_rounded).evaluate().length;
    final Map<String, int> perf = await _perf();
    // ignore: avoid_print
    print('PERF_SEND ack_wall_ms=$ackMs tick_marks=$done clocks_after=$clocksAfter '
        'perf_bubble=${perf['bubble']} perf_send_ack=${perf['send_ack']}');
    await tester.pumpAndSettle();

    expect(visible, isTrue, reason: 'الفقاعة لازم تكون ظاهرة قبل رد السيرفر');
    expect(sendCalls, 1, reason: 'نداء إرسال واحد للرسالة الواحدة');
    expect(callsOnPath, lessThanOrEqualTo(3),
        reason: 'مسار الإرسال ما يعملش شغل شبكة زيادة قبل الفقاعة');
    expect(done, greaterThanOrEqualTo(1),
        reason: 'التيك لازم يتغير بعد التأكيد');
    expect(clocksAfter, 0, reason: 'الساعة تختفي بعد ما السيرفر يأكد');
  });

  testWidgets('فقاعة مؤقتة للصوت والفيديو: تظهر قبل الرفع وبالنسبة',
      (tester) async {
    final ValueNotifier<double> progress = ValueNotifier<double>(0);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Column(
          children: <Widget>[
            PendingMediaBubble(
              kind: PendingMediaKind.voice,
              mine: true,
              seconds: 7,
              progress: progress,
            ),
            PendingMediaBubble(
              kind: PendingMediaKind.video,
              mine: false,
              seconds: 0,
              progress: progress,
            ),
          ],
        ),
      ),
    ));
    await tester.pump();

    // الفقاعتين موجودين قبل أي رفع، والصوت بيعرض مدته.
    expect(find.byType(PendingMediaBubble), findsNWidgets(2));
    expect(find.textContaining('٠٧'), findsOneWidget);
    expect(find.text('بيترفع…'), findsNWidgets(2));

    // النسبة بتتحدّث من نفس الـnotifier اللي شريط الرفع بيقرا منه.
    progress.value = 0.45;
    await tester.pump();
    expect(find.textContaining('٤٥'), findsNWidgets(2));
    expect(find.text('بيترفع…'), findsNothing);
    progress.dispose();
  });
}

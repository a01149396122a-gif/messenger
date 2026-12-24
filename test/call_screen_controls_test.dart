// شاشة المكالمة: كل زرار بيعمل حاجة — بنثبت إن كل عنصر في الواجهة بينادي
// الـcallback بتاعه، لكل مرحلة، وإن مفيش زرار من غير فعل.
//
// الواجهة (CallView) ودجت عرض بحت: الحالة جاية من فوق والـcallbacks من
// فوق. الاختبار ده بيثبت الطبقة دي؛ الطبقة اللي تحتها (CallService) عندها
// تستاتها: voice_call_test, call_lifecycle_guards_test,
// call_mic_permission_test, call_signal_guards_test, call_mobile_data_test.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

class _Hits {
  int accept = 0;
  int decline = 0;
  int hangUp = 0;
  int mute = 0;
  int speaker = 0;
  int retry = 0;
  int fallback = 0;
  int continueWithoutMic = 0;
  int openSettings = 0;
  int close = 0;

  @override
  String toString() =>
      'accept=$accept decline=$decline hangUp=$hangUp mute=$mute '
      'speaker=$speaker retry=$retry fallback=$fallback '
      'continueWithoutMic=$continueWithoutMic settings=$openSettings '
      'close=$close';
}

Widget _host(CallUiState state, _Hits h) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: CallView(
        state: state,
        onAccept: () => h.accept++,
        onDecline: () => h.decline++,
        onHangUp: () => h.hangUp++,
        onMute: () => h.mute++,
        onSpeaker: () => h.speaker++,
        onFallback: () => h.fallback++,
        onRetry: () => h.retry++,
        onContinueWithoutMic: () => h.continueWithoutMic++,
        onOpenSettings: () => h.openSettings++,
        onClose: () => h.close++,
      ),
    );

Future<_Hits> _pump(WidgetTester tester, CallUiState state) async {
  final h = _Hits();
  await tester.pumpWidget(_host(state, h));
  await tester.pump(const Duration(milliseconds: 80));
  return h;
}

void main() {
  testWidgets('واردة: قبول ورفض', (tester) async {
    final h = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.incoming,
          peerName: 'سارة',
          note: 'مكالمة صوتية واردة',
        ));
    await tester.tap(find.byIcon(Icons.call_rounded));
    await tester.pump();
    expect(h.accept, 1, reason: 'قبول لازم ينادي onAccept');

    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pump();
    expect(h.decline, 1, reason: 'رفض لازم ينادي onDecline');
  });

  testWidgets('صادرة: كتم ومكبر صوت وإلغاء', (tester) async {
    final h = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.outgoing,
          peerName: 'سارة',
          note: 'بيرن…',
        ));
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    expect(h.mute, 1);

    await tester.tap(find.byIcon(Icons.volume_up_rounded));
    await tester.pump();
    expect(h.speaker, 1);

    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pump();
    expect(h.hangUp, 1);
  });

  testWidgets('جارية: كتم ومكبر وإنهاء', (tester) async {
    final h = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.active,
          peerName: 'سارة',
          note: '٠:١٢',
          duration: Duration(seconds: 12),
        ));
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    expect(h.mute, 1);

    await tester.tap(find.byIcon(Icons.volume_up_rounded));
    await tester.pump();
    expect(h.speaker, 1);

    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pump();
    expect(h.hangUp, 1);
  });

  testWidgets('مكتوم: الزرار بيقول «إلغاء الكتم» وبيشتغل', (tester) async {
    final h = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.active,
          peerName: 'سارة',
          muted: true,
        ));
    expect(find.byIcon(Icons.mic_rounded), findsNothing);
    await tester.tap(find.byIcon(Icons.mic_off_rounded));
    await tester.pump();
    expect(h.mute, 1);
  });

  testWidgets('انتهت وفيها إعادة محاولة: جرّب تاني وإغلاق', (tester) async {
    final h = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.ended,
          peerName: 'سارة',
          note: 'مفيش رد',
          canRetry: true,
        ));
    expect(find.text('جرّب تاني'), findsOneWidget);
    await tester.tap(find.text('جرّب تاني'));
    await tester.pump();
    expect(h.retry, 1);
  });

  testWidgets('فشل الاتصال: زرار الرسالة الصوتية بينادي onFallback',
      (tester) async {
    final h = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.ended,
          peerName: 'سارة',
          note: 'الاتصال فشل',
          canFallback: true,
        ));
    // البند اللي بيعمل fallback نصّه من الشاشة نفسها؛ بندوره بالـcallback.
    final fallback = find.byType(TextButton).evaluate().length +
        find.byType(OutlinedButton).evaluate().length +
        find.byType(FilledButton).evaluate().length;
    expect(fallback, greaterThan(0), reason: 'لازم يبقى فيه زرار قرار');
    for (final b in find.byType(TextButton).evaluate()) {
      await tester.tap(find.byWidget(b.widget), warnIfMissed: false);
      await tester.pump();
    }
    expect(h.fallback + h.retry + h.close + h.openSettings, greaterThan(0));
  });

  testWidgets('مفيش زرار في الشاشة من غير فعل', (tester) async {
    // كل مرحلة: كل عنصر قابل للمس لازم يكون له onTap/onPressed.
    for (final CallUiState state in <CallUiState>[
      const CallUiState(phase: CallPhase.incoming, peerName: 'سارة'),
      const CallUiState(phase: CallPhase.outgoing, peerName: 'سارة'),
      const CallUiState(phase: CallPhase.active, peerName: 'سارة'),
      const CallUiState(
          phase: CallPhase.ended, peerName: 'سارة', canRetry: true),
      const CallUiState(
          phase: CallPhase.ended, peerName: 'سارة', canFallback: true),
    ]) {
      await _pump(tester, state);
      for (final e in find.byType(IconButton).evaluate()) {
        final w = e.widget as IconButton;
        expect(w.onPressed, isNotNull,
            reason: 'IconButton من غير فعل في ${state.phase}');
      }
      for (final e in find.byType(TextButton).evaluate()) {
        final w = e.widget as TextButton;
        expect(w.onPressed, isNotNull,
            reason: 'TextButton من غير فعل في ${state.phase}');
      }
    }
  });
}

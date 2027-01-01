import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/call_tokens.dart';

/// حارس أرقام شاشة المكالمة من `layout/0x7f0e033a.xml`:
/// - مجموعة الأزرار `0x7f0701d8` = **8dp** من الجنب (كانت 16).
/// - هوامش الزرار فوق/تحت `0x7f0701d3` = **8dp**.
/// - `header_text` فوق/تحت **16dp** (`0x7f0701e4`/`0x7f0701dc`) وفاصل
///   **0.5dp** (`0x7f071365`).
/// - أزرار المكالمة أيقونات بس — مفيش نص تحت الدايرة في الـAPK.
Future<void> _pump(WidgetTester tester, CallUiState state) async {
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
    home: CallView(
      state: state,
      onAccept: () {},
      onDecline: () {},
      onHangUp: () {},
      onMute: () {},
      onSpeaker: () {},
      onRetry: () {},
      onOpenSettings: () {},
      onClose: () {},
    ),
  ));
  await tester.pump(const Duration(milliseconds: 50));
}

const CallUiState _active = CallUiState(
  phase: CallPhase.active,
  peerName: 'سارة',
  note: 'مكالمة صوتية',
  duration: Duration(seconds: 65),
);

void main() {
  testWidgets('مفيش نص تحت أزرار المكالمة', (WidgetTester tester) async {
    await _pump(tester, _active);
    expect(find.text('كتم'), findsNothing);
    expect(find.text('مكبر الصوت'), findsNothing);
    expect(find.text('إنهاء'), findsNothing);
    // الأيقونة نفسها موجودة — الزرار لسه شغال.
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
  });

  testWidgets('هوامش الصف ٨ والفاصل ٠٫٥ وحشو الهيدر ١٦', (WidgetTester tester) async {
    await _pump(tester, _active);
    expect(CallTokens.callButtonsPadH, 8, reason: 'APK: 0x7f0701d8 = 8dp');
    // أول زرار من اليمين: 8dp هامش + نص عمود من 396/3.
    final Rect mic = tester.getRect(find.byIcon(Icons.mic_rounded));
    // أربع أزرار في الصف (كتم/سماعة/باد/إنهاء): عرض العمود 396/4.
    expect(412 - mic.center.dx, closeTo(8 + (412 - 16) / 8, 2),
        reason: 'هامش المجموعة 8dp');
    final Finder divider = find.byWidgetPredicate(
        (Widget w) => w is Container && w.constraints?.maxHeight == 0.5);
    expect(divider, findsOneWidget, reason: 'فاصل 0.5dp تحت الهيدر');
    expect(CallTokens.callHeaderPadV, 16,
        reason: 'APK: 0x7f0701e4 / 0x7f0701dc = 16dp');
    // المسافة المرئية أقل من 16 لأن صندوق سطر النص أطول من الحروف نفسها.
    //
    // النص المتوقع اتغيّر في المنتج: المرحلة النشطة بقت «متصل» والخدمة
    // بتحط «مكالمة صوتية» في `note` — و`callStatusText` بيدي الـnote
    // الأولوية. التست كان لسه بيدوّر على «جارية» فكان بيفشل على نص مش
    // موجود، مش على مسافة غلط. القياس نفسه ما اتغيّرش.
    final double statusBottom =
        tester.getRect(find.text('مكالمة صوتية').first).bottom;
    expect(tester.getRect(divider).top - statusBottom, greaterThan(10),
        reason: 'الفاصل تحت نص الحالة بمسافة الهيدر');
  });

  testWidgets('الواردة: حاويتين ١٨٠dp والزرار تحت', (WidgetTester tester) async {
    await _pump(
      tester,
      const CallUiState(
        phase: CallPhase.incoming,
        peerName: 'سارة',
        note: 'مكالمة صوتية واردة',
      ),
    );
    expect(CallTokens.callIncomingRowHeight, 180,
        reason: 'APK: 0x7f0e01b6 حاويات الرد 180dp');
    final Rect accept = tester.getRect(find.byIcon(Icons.call_rounded));
    final Rect decline = tester.getRect(find.byIcon(Icons.call_end_rounded));
    // نص الشاشة لكل حاوية: 8dp هامش + 198dp نص، والزرار في نص الحاوية.
    expect(412 - accept.center.dx, closeTo(8 + 99, 3),
        reason: 'قبول في نص النص اليمين');
    expect(decline.center.dx, closeTo(8 + 99, 3), reason: 'رفض في نص النص الشمال');
    // الزرار ملزوق في قاع الحاوية، مش متوسّطها.
    expect((accept.bottom - decline.bottom).abs(), lessThan(1));
  });
}

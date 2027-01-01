@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطات شاشة المكالمة نفسها (مش شاشة التشخيص).
///
/// قبل كده كان فيه `shots/call_dark.png` و`call_light.png` من غير أي تست
/// بيكتبهم، ففضلوا صور قديمة من شجرة أقدم وأي حد يشوفهم يتلخبط. التست ده
/// هو اللي بيولّدهم دلوقتي على بيئة CI.
Widget _host(CallUiState state, {required Brightness brightness}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
    builder: (context, child) => Directionality(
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
  );
}

void main() {
  const state = CallUiState(
    phase: CallPhase.active,
    peerName: 'سارة',
    note: 'مكالمة صوتية',
    duration: Duration(seconds: 65),
  );

  for (final brightness in <Brightness>[Brightness.dark, Brightness.light]) {
    final label = brightness == Brightness.dark ? 'dark' : 'light';
    testWidgets('لقطة شاشة المكالمة — $label', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(state, brightness: brightness));
      await tester.pump(const Duration(milliseconds: 50));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/call_ui_$label.png'),
      );
    });
  }
}

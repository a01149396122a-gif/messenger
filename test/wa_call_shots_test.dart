@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطة شاشة المكالمة على 412 (داكن) — المرجع البصري لباتش أرقام الـAPK.
void main() {
  testWidgets('شاشة المكالمة ٤١٢', (WidgetTester tester) async {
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
        state: const CallUiState(
          phase: CallPhase.active,
          peerName: 'سارة',
          note: 'مكالمة صوتية',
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
    ));
    await tester.pump(const Duration(milliseconds: 50));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/wa_call_412.png'),
    );
  });

  testWidgets('شاشة المكالمة الواردة ٤١٢', (WidgetTester tester) async {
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
    ));
    await tester.pump(const Duration(milliseconds: 50));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/wa_call_incoming_412.png'),
    );
  });
}

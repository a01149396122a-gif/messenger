import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_diagnostics.dart';
import 'package:messenger/features/calls/call_diagnostics_screen.dart';
import 'package:messenger/features/calls/call_network.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطة لشاشة التشخيص عشان تتراجع بصريًا قبل ما تتسلّم.
///   flutter test test/call_diagnostics_shot_test.dart --update-goldens
Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo');
  var has = false;
  for (final weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    has = true;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (has) await cairo.load();
}

void main() {
  testWidgets('شاشة التشخيص شكلها مقروء', (tester) async {
    await _loadFonts();
    final start = DateTime(2026, 12, 21, 13, 4, 12);
    final items = <CallDiagnostics>[
      CallDiagnostics(
        callId: 'a',
        networkKind: CallNetworkKind.cellular,
        relayOnly: true,
        startedAt: start,
        offerSentAt: start.add(const Duration(milliseconds: 350)),
        answerReceivedAt: start.add(const Duration(seconds: 2)),
        iceConnectedAt: start.add(const Duration(seconds: 3)),
        endedAt: start.add(const Duration(minutes: 2)),
        candidatePairType: 'relay',
        localCandidateType: 'relay',
        remoteCandidateType: 'relay',
        rttMs: 147,
        jitterMs: 9,
        lossPercent: 0.4,
        endReason: 'hangup',
      ),
      CallDiagnostics(
        callId: 'b',
        networkKind: CallNetworkKind.wifi,
        startedAt: start.subtract(const Duration(hours: 3)),
        answerReceivedAt: start.subtract(const Duration(hours: 3)).add(const Duration(seconds: 1)),
        iceConnectedAt: start.subtract(const Duration(hours: 3)).add(const Duration(seconds: 1)),
        iceRetries: 1,
        candidatePairType: 'host',
        localCandidateType: 'host',
        remoteCandidateType: 'srflx',
        rttMs: 34,
        jitterMs: 3,
        lossPercent: 0,
        endReason: 'no_answer',
      ),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'call_diagnostics_v1': jsonEncode(items.map((e) => e.toJson()).toList()),
    });

    // التطبيق عربي بالكامل (RTL). من غير الاتجاه ده اللقطة مش بتمثل اللي
    // المستخدم بيشوفه: العنوان والعناصر بتتحاذى شمال.
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Cairo', useMaterial3: true),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: CallDiagnosticsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(CallDiagnosticsScreen),
      matchesGoldenFile('shots/call_diagnostics.png'),
    );
  });
}

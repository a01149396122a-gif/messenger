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
        turnServers: 4,
        iceSource: 'function',
        localRelayCandidates: 1,
        remoteCandidates: 2,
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
        turnServers: 4,
        iceSource: 'function',
        localRelayCandidates: 0,
        remoteCandidates: 3,
        endReason: 'no_answer',
      ),
    ];
    // الحالة اللي بتوجع: فشل ICE مع TURN متاح بس مفيش مسار relay من
    // الشبكة دي. التلميح لازم يقول كده صريح.
    items.add(CallDiagnostics(
      callId: 'c',
      networkKind: CallNetworkKind.cellular,
      relayOnly: true,
      startedAt: start.subtract(const Duration(hours: 6)),
      offerSentAt: start.subtract(const Duration(hours: 6)).add(const Duration(milliseconds: 500)),
      answerReceivedAt:
          start.subtract(const Duration(hours: 6)).add(const Duration(seconds: 2)),
      iceRetries: 1,
      turnServers: 4,
      iceSource: 'function',
      localRelayCandidates: 0,
      remoteCandidates: 2,
      endReason: 'ice_failed',
    ));
    SharedPreferences.setMockInitialValues(<String, Object>{
      'call_diagnostics_v1': jsonEncode(items.map((e) => e.toJson()).toList()),
    });

    // التطبيق عربي بالكامل (RTL). من غير الاتجاه ده اللقطة مش بتمثل اللي
    // المستخدم بيشوفه: العنوان والعناصر بتتحاذى شمال.
    // مقاس طويل عشان الثلاث مكالمات (ناجحة، فاشلة، ومحدش رد) يبانوا في
    // صورة واحدة تتبعت زي ما هي.
    tester.view.physicalSize = const Size(900, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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

    // ترتيب التاريخ للقارئ المصري: يوم/شهر، والساعة ٢٤ ساعة. الاتنين
    // متأكدين هنا مش من اللقطة بس، عشان ما يتغيروش من غير ما حد ياخد باله.
    // أرقام عربية-هندية من Ar: يوم/شهر ثم ساعة ٢٤.
    expect(find.textContaining('٢١/١٢ ١٣:٠٤'), findsOneWidget);
    expect(find.textContaining('٢١/١٢ ١٠:٠٤'), findsOneWidget);
    // مفيش أي رقم لاتيني في أي سطر على الشاشة.
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .toList();
    for (final line in texts) {
      expect(
        RegExp(r'[0-9]').hasMatch(line),
        isFalse,
        reason: 'سطر فيه أرقام لاتينية: $line',
      );
    }

    // علامة النسبة لازم تيجي بعد الرقم مش قبله: «٠.٤٪» مش «٪٤.٠».
    // العزل الاتجاهي (LRI…PDI) هو اللي بيمنع القلب ده في السطر العربي.
    // العلامة نفسها عربية (٪ U+066A) زي باقي أرقام الواجهة، مش `%`.
    String plain(String value) =>
        value.replaceAll('\u2066', '').replaceAll('\u2069', '');
    final loss = texts.firstWhere((line) => line.contains('فقد الباكت'));
    expect(plain(loss).trimRight().endsWith('٪'), isTrue,
        reason: 'علامة النسبة مش في آخر السطر: ${plain(loss)}');
    final lossValue = plain(loss).split(':').last.trim();
    expect(lossValue.endsWith('٪'), isTrue,
        reason: 'القيمة نفسها مش منتهية بالنسبة: $lossValue');
    expect(lossValue.startsWith('٪'), isFalse);

    // نفس الشكل في RTT والتذبذب: الرقم جوه عزل والوحدة بعده.
    for (final label in <String>['زمن الذهاب والعودة', 'التذبذب']) {
      final line = texts.firstWhere((value) => value.contains(label));
      expect(plain(line).trimRight().endsWith('مللي'), isTrue,
          reason: 'الوحدة مش في آخر سطر $label: ${plain(line)}');
    }
    // ١٢ ساعة صباحًا/مساءً مش مقبول: مفيش AM/PM ولا ساعة أكبر من ٢٣.
    expect(find.textContaining('AM'), findsNothing);
    expect(find.textContaining('PM'), findsNothing);

    // التلميح بيحدد السبب من غير تخمين.
    expect(
      find.textContaining('السيرفر الوسيط متاح بس ما رجّعش أي مسار'),
      findsOneWidget,
    );

    await expectLater(
      find.byType(CallDiagnosticsScreen),
      matchesGoldenFile('shots/call_diagnostics.png'),
    );
  });
}

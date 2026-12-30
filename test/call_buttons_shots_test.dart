@Tags(['golden'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

/// كل أزرار شاشة المكالمة لازم تكون مرسومة فعلًا على 320 و412، مش موجودة في
/// شجرة الـsemantics وبس. الاختبار بيقيس مكان كل زرار على الشاشة وبيسيب صورة
/// لكل عرض عشان تتراجع بالعين.
Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  final dir = Directory('/downloads');
  if (!dir.existsSync()) return;
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary) return;
  ByteData? data;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
  });
  if (data == null) return;
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

Future<GlobalKey> _pump(
  WidgetTester tester,
  CallUiState state, {
  required double width,
  required double height,
}) async {
  tester.view.physicalSize = Size(width * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  final key = GlobalKey();
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: RepaintBoundary(
      key: key,
      child: CallView(
        state: state,
        onAccept: () {},
        onDecline: () {},
        onHangUp: () {},
        onMute: () {},
        onSpeaker: () {},
        onRetry: () {},
        onContinueWithoutMic: () {},
      ),
    ),
  ));
  await tester.pump();
  return key;
}

void main() {
  tearDown(() {});

  for (final size in <List<double>>[
    <double>[320, 640],
    <double>[412, 915],
  ]) {
    final w = size[0];
    final h = size[1];

    testWidgets('كل أزرار المكالمة مرسومة على ${w.toInt()}', (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final key = await _pump(
        tester,
        const CallUiState(phase: CallPhase.active, peerName: 'سارة'),
        width: w,
        height: h,
      );
      expect(tester.takeException(), isNull);

      final screen = Offset.zero & Size(w, h);
      for (final icon in <IconData>[
        Icons.mic_rounded,
        // زرار السماعة بقى الأيقونة القياسية volume_up_rounded في الموجة
        // الجديدة (كان hearing_rounded) — نفس الزرار ونفس السلوك.
        Icons.volume_up_rounded,
        Icons.call_end_rounded,
      ]) {
        final finder = find.byIcon(icon);
        expect(finder, findsOneWidget, reason: 'أيقونة $icon مش موجودة');
        final rect = tester.getRect(finder);
        expect(rect.width, greaterThan(0), reason: 'أيقونة $icon مش مرسومة');
        expect(rect.height, greaterThan(0));
        expect(
          screen.contains(rect.center),
          isTrue,
          reason: 'أيقونة $icon بره الشاشة على ${w.toInt()}',
        );
      }
      await _shot(tester, key, 'call-buttons-${w.toInt()}-active');
    });

    testWidgets('قبول والمايك فشل: الخيارين ظاهرين قبل الاتصال (${w.toInt()})',
        (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final key = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.connecting,
          peerName: 'سارة',
          note: 'بيتوصل…',
          micError: 'مفيش ميكروفون متاح على الجهاز',
          canRetry: true,
        ),
        width: w,
        height: h,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('جرّب المايك تاني'), findsOneWidget);
      expect(find.text('استمر بدون مايك'), findsOneWidget);
      final rect = tester.getRect(find.text('استمر بدون مايك'));
      expect((Offset.zero & Size(w, h)).contains(rect.center), isTrue,
          reason: 'زرار «استمر بدون مايك» بره الشاشة');
      await _shot(tester, key, 'call-buttons-${w.toInt()}-accepted-nomic');
    });

    testWidgets('المايك فشل: الرنين شغال والخيارين مرسومين على ${w.toInt()}',
        (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final key = await _pump(
        tester,
        const CallUiState(
          phase: CallPhase.outgoing,
          peerName: 'سارة',
          note: 'بيرن…',
          micError: 'المتصفح/النظام مش سامح بالميكروفون',
          canRetry: true,
        ),
        width: w,
        height: h,
      );
      expect(tester.takeException(), isNull);

      expect(find.text('بيرن…'), findsOneWidget);
      expect(find.text('جرّب المايك تاني'), findsOneWidget);
      expect(find.text('استمر بدون مايك'), findsOneWidget);
      for (final icon in <IconData>[Icons.mic_rounded, Icons.call_end_rounded]) {
        final rect = tester.getRect(find.byIcon(icon));
        expect(rect.width, greaterThan(0));
        expect((Offset.zero & Size(w, h)).contains(rect.center), isTrue,
            reason: 'أيقونة $icon بره الشاشة');
      }
      await _shot(tester, key, 'call-buttons-${w.toInt()}-micfail');
    });
  }
}

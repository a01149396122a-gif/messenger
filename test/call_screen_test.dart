import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

/// اختبار واجهة شاشة المكالمة في حالاتها الأربعة.
///
/// وكمان بيحفظ لقطات PNG في /downloads لو المجلد موجود (على جهاز المطوّر)،
/// عشان الشاشات تتراجع بالعين مش بالكود بس.
const List<String> _fontAssets = <String>[
  'assets/fonts/IBMPlexSansArabic-400.ttf',
  'assets/fonts/IBMPlexSansArabic-500.ttf',
  'assets/fonts/IBMPlexSansArabic-600.ttf',
  'assets/fonts/IBMPlexSansArabic-700.ttf',
];

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final asset in _fontAssets) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();

  // خط بديل للأرقام: خط التطبيق اللي في الريبو مش فيه أرقام لاتينية، وعلى
  // الجهاز النظام بيحط خط احتياطي. هنا بنعمل نفس الحاجة عشان اللقطات تبان
  // زي الجهاز بالظبط.
  for (final candidate in <String>[
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
  ]) {
    final file = File(candidate);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    final fallback = FontLoader('CallFallback')
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await fallback.load();
    break;
  }

  // أيقونات Material مش موجودة في بيئة الاختبار افتراضيًا.
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null || root.isEmpty) return;
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!icons.existsSync()) return;
  final bytes = icons.readAsBytesSync();
  final iconLoader = FontLoader('MaterialIcons')
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  await iconLoader.load();
}

Widget _host(CallUiState state) {
  final base = AppTheme.dark();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    // نفس الثيم، ومعاه خط احتياطي للأرقام زي ما النظام بيعمل على الجهاز.
    theme: base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamilyFallback: const <String>['CallFallback'],
      ),
    ),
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

Future<void> _shoot(WidgetTester tester, GlobalKey key, String name) async {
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
  File('${dir.path}/call-$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  Future<void> pumpState(WidgetTester tester, CallUiState state) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(state));
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('مكالمة واردة: قبول ورفض', (tester) async {
    final key = GlobalKey();
    await pumpState(
      tester,
      const CallUiState(
        phase: CallPhase.incoming,
        peerName: 'سارة',
        note: 'مكالمة صوتية واردة',
      ),
    );
    await tester.pumpWidget(RepaintBoundary(key: key, child: _host(const CallUiState(
      phase: CallPhase.incoming,
      peerName: 'سارة',
      note: 'مكالمة صوتية واردة',
    ))));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('قبول'), findsOneWidget);
    expect(find.text('رفض'), findsOneWidget);
    expect(find.text('سارة'), findsOneWidget);
    await _shoot(tester, key, 'incoming');
  });

  testWidgets('مكالمة صادرة: بيرن وإلغاء', (tester) async {
    final key = GlobalKey();
    const state = CallUiState(
      phase: CallPhase.outgoing,
      peerName: 'سارة',
      note: 'بيرن…',
    );
    await pumpState(tester, state);
    await tester.pumpWidget(RepaintBoundary(key: key, child: _host(state)));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('بيرن…'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
    await _shoot(tester, key, 'outgoing');
  });

  testWidgets('مكالمة جارية: كتم ومكبر ومدة وإنهاء', (tester) async {
    final key = GlobalKey();
    const state = CallUiState(
      phase: CallPhase.active,
      peerName: 'سارة',
      duration: Duration(seconds: 83),
      speakerOn: true,
    );
    await pumpState(tester, state);
    await tester.pumpWidget(RepaintBoundary(key: key, child: _host(state)));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('01:23'), findsOneWidget);
    expect(find.text('كتم'), findsOneWidget);
    expect(find.text('مكبر الصوت'), findsOneWidget);
    expect(find.text('إنهاء'), findsOneWidget);
    await _shoot(tester, key, 'active');
  });

  testWidgets('مكالمة مرفوضة: نص واضح', (tester) async {
    final key = GlobalKey();
    const state = CallUiState(
      phase: CallPhase.ended,
      peerName: 'سارة',
      note: 'مرفوضة',
      canRetry: true,
    );
    await pumpState(tester, state);
    await tester.pumpWidget(RepaintBoundary(key: key, child: _host(state)));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('مرفوضة'), findsOneWidget);
    // مكالمة فائتة/مرفوضة: طريق سريع للرد تاني + إغلاق.
    expect(find.text('جرّب تاني'), findsOneWidget);
    expect(find.text('إغلاق'), findsOneWidget);
    await _shoot(tester, key, 'ended');
  });

  testWidgets('انتهت عادي: إغلاق بس من غير إعادة محاولة', (tester) async {
    const state = CallUiState(
      phase: CallPhase.ended,
      peerName: 'سارة',
      note: 'انتهت المكالمة',
      duration: Duration(seconds: 65),
    );
    await pumpState(tester, state);
    expect(find.text('إغلاق'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsNothing);
  });

  testWidgets('فشل الاتصال: رسالة وزرار رسالة صوتية', (tester) async {
    final key = GlobalKey();
    const state = CallUiState(
      phase: CallPhase.ended,
      peerName: 'سارة',
      note: 'مفيش اتصال مباشر — جرّب شبكة تانية',
      canFallback: true,
    );
    await pumpState(tester, state);
    await tester.pumpWidget(RepaintBoundary(key: key, child: _host(state)));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('ابعت رسالة صوتية بدلًا من كده'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsOneWidget);
    expect(find.text('افتح الإعدادات'), findsOneWidget);
    expect(find.text('إغلاق'), findsOneWidget);
    await _shoot(tester, key, 'failed');
  });

  test('مدة المكالمة بتتنسق صح', () {
    expect(formatCallDuration(Duration.zero), '00:00');
    expect(formatCallDuration(const Duration(seconds: 9)), '00:09');
    expect(formatCallDuration(const Duration(seconds: 83)), '01:23');
    expect(formatCallDuration(const Duration(minutes: 59, seconds: 59)), '59:59');
    expect(
      formatCallDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '01:02:03',
    );
  });
}

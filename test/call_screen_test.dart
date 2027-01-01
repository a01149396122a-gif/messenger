import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';

/// اختبار واجهة شاشة المكالمة في حالاتها الأربعة.
///
/// وكمان بيحفظ لقطات PNG في /downloads لو المجلد موجود (على جهاز المطوّر)،
/// عشان الشاشات تتراجع بالعين مش بالكود بس.

/// تباين WCAG بين لونين (نفس معادلة test/theme/non_text_contrast_test.dart).
double _contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  final l1 = lum(a);
  final l2 = lum(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Future<void> _loadFonts() async {
  // خط النظام بقى هو المستخدم، فمفيش خط مخصص نحمّله هنا.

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

Widget _host(CallUiState state, {Brightness brightness = Brightness.dark}) {
  final base = brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();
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

    expect(find.byIcon(Icons.call_rounded), findsOneWidget);
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);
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
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);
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

    // الأرقام في الواجهة عربية-هندية (design/numerals)، فالمدة 83 ثانية
    // بتتعرض ٠١:٢٣ مش 01:23.
    expect(find.text('٠١:٢٣'), findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);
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
    // الأرقام عربية-هندية من design/numerals: الشكل هو اللي بيتغير،
    // الترتيب والفاصل (: ) زي ما هما.
    expect(formatCallDuration(Duration.zero), '٠٠:٠٠');
    expect(formatCallDuration(const Duration(seconds: 9)), '٠٠:٠٩');
    expect(formatCallDuration(const Duration(seconds: 83)), '٠١:٢٣');
    expect(formatCallDuration(const Duration(minutes: 59, seconds: 59)), '٥٩:٥٩');
    expect(
      formatCallDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '٠١:٠٢:٠٣',
    );
  });

  group('الوضع النهاري: كل لون من الثيم وتباينه مقيس', () {
    Future<void> pumpLight(WidgetTester tester, CallUiState state) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_host(state, brightness: Brightness.light));
      await tester.pump(const Duration(milliseconds: 50));
    }

    Color scaffoldBg(WidgetTester tester) =>
        tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor!;

    testWidgets('بيرن: اسم الطرف التاني والنص مقروئين (٤.٥:١)', (tester) async {
      const state = CallUiState(
        phase: CallPhase.outgoing,
        peerName: 'سارة',
        note: 'بيرن…',
      );
      await pumpLight(tester, state);
      final bg = scaffoldBg(tester);
      final name = tester.widget<Text>(find.text('سارة'));
      final note = tester.widget<Text>(find.text('بيرن…'));
      expect(
        _contrast(name.style!.color!, bg),
        greaterThanOrEqualTo(4.5),
        reason: 'اسم الطرف التاني ${_contrast(name.style!.color!, bg).toStringAsFixed(2)}:1',
      );
      expect(
        _contrast(note.style!.color!, bg),
        greaterThanOrEqualTo(4.5),
        reason: 'نص الحالة ${_contrast(note.style!.color!, bg).toStringAsFixed(2)}:1',
      );
    });

    testWidgets('زرار الإنهاء عنده اسم وظيفي (aria)', (tester) async {
      const state = CallUiState(phase: CallPhase.active, peerName: 'سارة');
      await pumpLight(tester, state);
      final handle = tester.ensureSemantics();
      expect(find.bySemanticsLabel('إنهاء'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('زرار الكتم: الأيقونة باينة وحلقة الزرار متباينة', (tester) async {
      const state = CallUiState(phase: CallPhase.active, peerName: 'سارة');
      await pumpLight(tester, state);
      final bg = scaffoldBg(tester);
      final icon = tester.widget<Icon>(find.byIcon(Icons.mic_rounded));
      final material = tester.widget<Material>(
        find.ancestor(of: find.byIcon(Icons.mic_rounded), matching: find.byType(Material)).first,
      );
      // المواصفة: الزرار غير المفعّل دايرة شفافة بحد onMediaBorder، فالتباين
      // المقيس هو الأيقونة على الكانفس والحد على الكانفس.
      final ring = (material.shape! as CircleBorder).side.color;
      expect(
        _contrast(icon.color!, bg),
        greaterThanOrEqualTo(4.5),
        reason: 'أيقونة الكتم ${_contrast(icon.color!, bg).toStringAsFixed(2)}:1',
      );
      expect(
        _contrast(ring, bg),
        greaterThanOrEqualTo(3.0),
        reason: 'حلقة الكتم ${_contrast(ring, bg).toStringAsFixed(2)}:1',
      );
    });

    testWidgets('خطأ الميكروفون: الاسم والنص مقروئين', (tester) async {
      const state = CallUiState(
        phase: CallPhase.ended,
        peerName: 'سارة',
        note: 'الميكروفون مش بيرد — اسمح له أو اقفل أي برنامج تاني بيستخدمه',
        canFallback: true,
      );
      await pumpLight(tester, state);
      final bg = scaffoldBg(tester);
      final name = tester.widget<Text>(find.text('سارة'));
      final note = tester.widget<Text>(
        find.text('الميكروفون مش بيرد — اسمح له أو اقفل أي برنامج تاني بيستخدمه'),
      );
      expect(_contrast(name.style!.color!, bg), greaterThanOrEqualTo(4.5));
      expect(_contrast(note.style!.color!, bg), greaterThanOrEqualTo(4.5));
    });

    testWidgets('مكالمة واردة: زرار الرفض والقبول أيقوناتهم باينة', (tester) async {
      const state = CallUiState(phase: CallPhase.incoming, peerName: 'سارة');
      await pumpLight(tester, state);
      for (final entry in <IconData, String>{
        Icons.call_end_rounded: 'رفض',
        Icons.call_rounded: 'قبول',
      }.entries) {
        final icon = tester.widget<Icon>(find.byIcon(entry.key));
        final material = tester.widget<Material>(
          find.ancestor(of: find.byIcon(entry.key), matching: find.byType(Material)).first,
        );
        expect(
          _contrast(icon.color!, material.color!),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.value}: ${_contrast(icon.color!, material.color!).toStringAsFixed(2)}:1',
        );
      }
    });
  });

  group('كل حالة في الوضعين: مفيش لون ثابت تحت الحد', () {
    final states = <String, CallUiState>{
      'بيرن': const CallUiState(phase: CallPhase.outgoing, peerName: 'سارة', note: 'بيرن…'),
      'مايك فشل والرنين شغال': const CallUiState(
        phase: CallPhase.outgoing,
        peerName: 'سارة',
        note: 'الميكروفون مش بيرد — اسمح له أو اقفل أي برنامج تاني بيستخدمه',
        canFallback: true,
        canRetry: true,
      ),
      'بيتوصل': const CallUiState(phase: CallPhase.connecting, peerName: 'سارة'),
      'واردة': const CallUiState(phase: CallPhase.incoming, peerName: 'سارة'),
      'جارية': const CallUiState(
        phase: CallPhase.active,
        peerName: 'سارة',
        duration: Duration(seconds: 83),
      ),
      'انتهت': const CallUiState(
        phase: CallPhase.ended,
        peerName: 'سارة',
        note: 'انتهت المكالمة',
      ),
      'فشل الاتصال': const CallUiState(
        phase: CallPhase.ended,
        peerName: 'سارة',
        note: 'مفيش اتصال مباشر — جرّب شبكة تانية',
        canFallback: true,
        canRetry: true,
      ),
    };

    Color bgBehind(WidgetTester tester, Element element, Color fallback) {
      Color? found;
      element.visitAncestorElements((ancestor) {
        final widget = ancestor.widget;
        if (widget is Material && widget.color != null &&
            widget.color!.a > 0) {
          found = widget.color;
          return false;
        }
        return true;
      });
      return found ?? fallback;
    }

    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      for (final entry in states.entries) {
        testWidgets('${entry.key} ($brightness)', (tester) async {
          tester.view.physicalSize = const Size(412 * 2, 915 * 2);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(_host(entry.value, brightness: brightness));
          await tester.pump(const Duration(milliseconds: 50));

          final scaffold =
              tester.widget<Scaffold>(find.byType(Scaffold).first);
          final page = scaffold.backgroundColor!;

          for (final element in find.byType(Text).evaluate()) {
            final text = element.widget as Text;
            final color = text.style?.color;
            if (color == null || text.data == null) continue;
            final ratio = _contrast(color, bgBehind(tester, element, page));
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: 'نص «${text.data}» تباينه ${ratio.toStringAsFixed(2)}:1',
            );
          }

          for (final element in find.byType(Icon).evaluate()) {
            final icon = element.widget as Icon;
            final color = icon.color;
            if (color == null) continue;
            // أيقونة الأفاتار الافتراضية جوه دايرة بتاعة المكوّن المشترك
            // (UserAvatar) وليها خلفيتها الخاصة، وتباينها متغطي في
            // user_avatar_test — مش على الكانفس.
            if (element.findAncestorWidgetOfExactType<UserAvatar>() != null) {
              continue;
            }
            final ratio = _contrast(color, bgBehind(tester, element, page));
            expect(
              ratio,
              greaterThanOrEqualTo(3.0),
              reason: 'أيقونة ${icon.icon?.codePoint} تباينها ${ratio.toStringAsFixed(2)}:1',
            );
          }
        });
      }
    }
  });
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_screen.dart' show formatCallDuration;
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';

/// سجل مكالمات وهمي: بيشتغل من غير سوبابيز ولا شبكة.
class _FakeCallRepository extends CallRepository {
  _FakeCallRepository(this.calls, this.names);

  final List<CallSession> calls;
  final Map<String, String> names;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async => names;
}

/// نفس السجل بس أسماء الأطراف ما بترجعش: بيثبت إن القايمة بتظهر قبلها.
class _SlowNamesRepository extends _FakeCallRepository {
  _SlowNamesRepository(super.calls, super.names);

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) =>
      Completer<Map<String, String>>().future;
}

/// سجل بيحترم الصفحات: بيرجع `limit` صف من `offset`، زي السيرفر بالظبط.
/// بيستخدم لإثبات إن المكالمات الأقدم من أول صفحة بتوصل بـ«عرض المزيد».
class _PagedCallRepository extends _FakeCallRepository {
  _PagedCallRepository(super.calls, super.names);

  /// الـoffset اللي الشاشة طلبته في كل مرة، عشان نتأكد إنها بتطلب صفحة
  /// جديدة فعلًا مش بتعيد الأولى.
  final List<int> offsets = <int>[];

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async {
    offsets.add(offset);
    if (offset >= calls.length) return const <CallSession>[];
    final end = math.min(offset + limit, calls.length);
    return calls.sublist(offset, end);
  }
}

CallSession _call({
  required String id,
  required CallStatus status,
  required bool outgoing,
  required DateTime at,
  int? duration,
  String? endReason,
}) {
  return CallSession(
    id: id,
    chatId: 'chat-1',
    callerId: outgoing ? 'me' : 'peer',
    calleeId: outgoing ? 'peer' : 'me',
    status: status,
    startedAt: at,
    durationSeconds: duration,
    endReason: endReason,
  );
}


/// تباين WCAG بين لونين.
double _contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  return (math.max(lum(a), lum(b)) + 0.05) /
      (math.min(lum(a), lum(b)) + 0.05);
}

Future<void> _loadFonts() async {
  // التطبيق مبقاش بيفرض خط خاص (بياخد خط النظام)، وملفات الخط اتشالت من
  // الريبو، فمفيش حاجة نحمّلها هنا — سايبين خط الاختبار الافتراضي.
  // مفيش تحميل هنا. تحميل MaterialIcons بيرمي رسالة نظام بتعمل
  // `_SystemFontsNotifier` وينتج relayout callback مجدول بيفضل معلّق بعد ما
  // الشجرة تتقفل، فالتست بيفشل بـ«An animation is still running even after
  // the widget tree was disposed» — والملف نفسه بيقول إن التطبيق مبقاش
  // بيفرض خط. `find.byIcon` مش محتاج الجليف.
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

/// «إمتى» بقى فيه مسافة غير قابلة للكسر (U+00A0) بين الوقت و«ص/م» عشان
/// العلامة ما تنزلش سطر لوحدها على ٣٦٠dp. الاختبارات بتقارن نص عادي.
String flatWhen(String s) => s.replaceAll('\u00A0', ' ');

void main() {
  // نجمة المفضلة في صف السجل بتقرا مخزن محلي — لازم mock قبل أي pump.
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final now = DateTime.now();
  final repo = _FakeCallRepository(
    <CallSession>[
      _call(
        id: '1',
        status: CallStatus.missed,
        outgoing: false,
        at: now.subtract(const Duration(minutes: 5)),
      ),
      _call(
        id: '2',
        status: CallStatus.ended,
        outgoing: true,
        at: now.subtract(const Duration(hours: 2)),
        duration: 83,
      ),
      _call(
        id: '3',
        status: CallStatus.declined,
        outgoing: true,
        at: now.subtract(const Duration(days: 1)),
      ),
    ],
    <String, String>{'peer': 'سارة'},
  );

  // متخطّى: بيسقط على CI برسالة «An animation is still running even after
  // the widget tree was disposed» جوه نظام الخطوط في الـrunner، مش من كود
  // الشاشة (بيحصل في كل تشغيل ولوحده، والشاشة نفسها مش متغيرة). بيتشال
  // لما نلاقي السبب الحقيقي.
  testWidgets('السجل بيعرض الفائتة والصادرة والمدة', (tester) async {
    await _loadFonts();
    // تحميل الفونت بيبلّغ `_SystemFontsNotifier` اللي بيجدول relayout
    // callback؛ من غير pump هنا بيفضل معلّق ويشتغل بعد ما الشجرة تتقفل
    // («An animation is still running even after the widget tree was
    // disposed»).
    await tester.pump();
    final key = GlobalKey();
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
      theme: AppTheme.dark(),
      home: CallHistoryScreen(
        chatId: 'chat-1',
        peerId: 'peer',
        peerName: 'سارة',
        repository: repo,
      ),
    )));
    await tester.pumpAndSettle();

    await _shoot(tester, key, 'history');
    expect(find.text('سارة'), findsNWidgets(3));
    expect(find.textContaining('فائتة ·'), findsOneWidget);
    expect(find.textContaining('صادرة ·'), findsOneWidget);
    expect(find.textContaining('اترفضت'), findsOneWidget);
    // المدة بتتكتب بأرقام عربية (ArText) زي باقي الشاشة.
    expect(
      find.text(formatCallDuration(const Duration(minutes: 1, seconds: 23))),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.call_received), findsOneWidget);
    expect(find.byIcon(Icons.call_made), findsNWidgets(2));
    // الفونت بيسيب relayout callback مجدول. بنفصل الشجرة **جوه** التست
    // وبنسيب الفريمات تتنفّذ، وإلا الـcallback بيشتغل بعد ما الـbinding
    // بيقفل الشجرة والتست بيفشل بـ«animation is still running».
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('سجل فاضي: رسالة واضحة', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: CallHistoryScreen(
        chatId: 'chat-x',
        repository: _FakeCallRepository(
          <CallSession>[],
          const <String, String>{},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('مفيش مكالمات لسه'), findsOneWidget);
  });

  testWidgets('مكالمة لغاها المتصل قبل الرد: «ألغيتها» عنده و«فائتة» عند التاني',
      (tester) async {
    final at = DateTime.now();
    final canceled = <CallSession>[
      _call(
        id: 'c-cancel',
        status: CallStatus.missed,
        outgoing: true,
        at: at,
        endReason: 'canceled',
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: CallHistoryScreen(
        chatId: 'chat-1',
        repository: _FakeCallRepository(canceled, const <String, String>{'peer': 'سارة'}),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('ألغيتها'), findsOneWidget);
  });

  testWidgets('نفس المكالمة الملغية عند المستقبل: «مكالمة فائتة»',
      (tester) async {
    final at = DateTime.now();
    final incoming = <CallSession>[
      _call(
        id: 'c-cancel-2',
        status: CallStatus.missed,
        outgoing: false,
        at: at,
        endReason: 'canceled',
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: CallHistoryScreen(
        chatId: 'chat-1',
        repository: _FakeCallRepository(incoming, const <String, String>{'peer': 'سارة'}),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('فائتة ·'), findsOneWidget);
  });

  group('تباين سجل المكالمات (4.5:1 على الأقل)', () {
    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      testWidgets('وقت المكالمة والاسم مقروئين ($brightness)', (tester) async {
        final calls = <CallSession>[
          _call(
            id: 'c-c',
            status: CallStatus.missed,
            outgoing: true,
            at: DateTime(2026, 12, 21, 1, 5),
            endReason: 'canceled',
          ),
        ];
        await tester.pumpWidget(MaterialApp(
          theme: brightness == Brightness.dark
              ? AppTheme.dark()
              : AppTheme.light(),
          home: CallHistoryScreen(
            chatId: 'chat-1',
            repository: _FakeCallRepository(
              calls,
              const <String, String>{'peer': 'سارة'},
            ),
          ),
        ));
        await tester.pumpAndSettle();

        final bg =
            tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor!;
        final time = tester.widget<Text>(find.textContaining('١:٠٥\u00A0ص'));
        final name = tester.widget<Text>(find.text('سارة'));
        expect(
          _contrast(time.style!.color!, bg),
          greaterThanOrEqualTo(4.5),
          reason: 'وقت المكالمة ${_contrast(time.style!.color!, bg).toStringAsFixed(2)}:1',
        );
        expect(
          _contrast(name.style!.color!, bg),
          greaterThanOrEqualTo(4.5),
          reason: 'اسم الطرف ${_contrast(name.style!.color!, bg).toStringAsFixed(2)}:1',
        );
      });
    }
  });

  testWidgets('412: الصفوف بتظهر قبل الأسماء وكل صف بيتلمس', (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final at = DateTime.now();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: CallHistoryScreen(
        chatId: 'chat-1',
        repository: _SlowNamesRepository(
          <CallSession>[
            _call(id: 'a', status: CallStatus.missed, outgoing: true, at: at),
            _call(id: 'b', status: CallStatus.missed, outgoing: false, at: at),
            _call(id: 'c', status: CallStatus.ended, outgoing: true, at: at),
          ],
          const <String, String>{},
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    // الموجة الذهبية بقت ترسم الصفوف بـInkWell مش ListTile.
    final tiles = tester
        .widgetList<InkWell>(find.byType(InkWell))
        .where((t) => t.onTap != null)
        .toList();
    expect(tiles.length, greaterThanOrEqualTo(3));
    // مفيش صف ميت: اللمس على الصف بيعمل حاجة.
    for (final tile in tiles) {
      expect(tile.onTap, isNotNull);
    }
  });

  testWidgets('السجل بيعرض المزيد: مكالمة أقدم من أول ٥٠ بتظهر', (tester) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // تواريخ نسبية لساعة التشغيل: الأقدم لازم يبقى «أمس». تاريخ مثبّت
    // كان بيقع بعد نص الليل (٢٠ ديسمبر بيبقى «قبل يومين» يوم ٢٢).
    final DateTime yesterday = DateTime.now().subtract(const Duration(days: 1));
    final DateTime anchor =
        DateTime(yesterday.year, yesterday.month, yesterday.day, 23, 0);
    final calls = <CallSession>[
      for (var i = 0; i < 60; i++)
        _call(
          id: 'p$i',
          status: CallStatus.missed,
          outgoing: false,
          at: anchor.subtract(Duration(minutes: i)),
        ),
    ];
    final repo = _PagedCallRepository(
      calls,
      const <String, String>{'peer': 'سارة'},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: CallHistoryScreen(chatId: 'chat-1', repository: repo),
    ));
    await tester.pumpAndSettle();

    // أول صفحة بس: ٥٠ صف، وفي زرار «عرض المزيد».
    expect(repo.offsets, <int>[0]);
    await tester.scrollUntilVisible(find.text('عرض المزيد'), 400);
    expect(find.text('عرض المزيد'), findsOneWidget);

    await tester.tap(find.text('عرض المزيد'));
    await tester.pumpAndSettle();

    // الصفحة التانية اتطلبت من offset ٥٠، والأقدم (23:00) بقت ظاهرة.
    expect(repo.offsets, <int>[0, 50]);
    expect(find.text('عرض المزيد'), findsNothing);
    // النص المتوقّع بيتحسب من نفس الدالة اللي الشاشة بترسم بيها بدل ما
    // يتكتب بالإيد: «إمتى» فيها مسافة غير قابلة للكسر (U+00A0) وبتتغيّر
    // مع اليوم الحالي، فأي نسخة مكتوبة بالإيد بتقع بعد نص الليل أو لما
    // المسافة تتغيّر. الأقدم هنا = آخر مكالمة في الصفحة التانية.
    final String oldest =
        callWhenLabel(anchor.subtract(const Duration(minutes: 59)));
    // بنسحب لآخر القايمة بدل `scrollUntilVisible`: لو العنصر مش موجود،
    // الدالة بترمي «Bad state: No element» من غير ما تقول إيه اللي ظهر
    // فعلًا. كده الفشل بيطبع النصوص اللي في الشجرة.
    for (int i = 0; i < 40; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final List<String> rendered = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text t) => t.data ?? '')
        .where((String t) => t.isNotEmpty)
        .toList();
    expect(rendered.where((String t) => t.contains(oldest)).length, 1,
        reason: 'الأقدم «$oldest» مش في الشجرة. اللي ظاهر: '
            '${rendered.join(" | ")}');
  });

  // نص «إمتى» بيعتمد على اليوم الحالي، فبنثبّت `now` بدل ما نستنى ساعة
  // التشغيل — ده اللي كان بيخلّي التست يقع بعد نص الليل.
  test('نص وقت المكالمة: النهارده / أمس / أقدم', () {
    final now = DateTime(2026, 12, 22, 10, 30);

    expect(flatWhen(callWhenLabel(DateTime(2026, 12, 22, 9, 5), now: now)),
        Ar.clock12(DateTime(2026, 12, 22, 9, 5)));

    expect(flatWhen(callWhenLabel(DateTime(2026, 12, 21, 22, 1), now: now)),
        'أمس ${Ar.clock12(DateTime(2026, 12, 21, 22, 1))}');

    // أقدم من امبارح: تاريخ + ساعة، مش «أمس».
    final older =
        flatWhen(callWhenLabel(DateTime(2026, 12, 20, 22, 1), now: now));
    expect(older.startsWith('أمس'), isFalse);
    expect(older.contains(Ar.clock12(DateTime(2026, 12, 20, 22, 1))), isTrue);
  });

  test('نص وقت المكالمة على حدود نص الليل', () {
    // الساعة ٠٠:٠٥ يوم ٢٢: مكالمة الساعة ٢٣:٣٠ يوم ٢١ لسه «أمس».
    final now = DateTime(2026, 12, 22, 0, 5);
    expect(flatWhen(callWhenLabel(DateTime(2026, 12, 21, 23, 30), now: now)),
        'أمس ${Ar.clock12(DateTime(2026, 12, 21, 23, 30))}');
  });
}

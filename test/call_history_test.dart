import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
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
  Future<List<CallSession>> recentCalls({int limit = 50}) async => calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async => names;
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

Future<void> _loadFonts() async {
  // التطبيق مبقاش بيفرض خط خاص (بياخد خط النظام)، وملفات الخط اتشالت من
  // الريبو، فمفيش حاجة نحمّلها هنا — سايبين خط الاختبار الافتراضي.
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null || root.isEmpty) return;
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!icons.existsSync()) return;
  final bytes = icons.readAsBytesSync();
  final iconLoader = FontLoader('MaterialIcons')
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  await iconLoader.load();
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

  testWidgets('السجل بيعرض الفائتة والصادرة والمدة', (tester) async {
    await _loadFonts();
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
    expect(find.textContaining('مكالمة فائتة'), findsOneWidget);
    expect(find.textContaining('مكالمة صادرة'), findsOneWidget);
    expect(find.textContaining('اترفضت'), findsOneWidget);
    expect(find.text('01:23'), findsOneWidget);
    expect(find.byIcon(Icons.call_received), findsOneWidget);
    expect(find.byIcon(Icons.call_made), findsNWidgets(2));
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

  testWidgets('نفس المكالمة الملغية عند المستقبل: «مكالمة فائتة»', (tester) async {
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
    expect(find.textContaining('مكالمة فائتة'), findsOneWidget);
  });
}

@Tags(['golden'])
library;

// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// رندر golden لتبويب «المكالمات» نفسه (`CallHistoryScreen`) — بالإذن
/// مقفول، فالبانر ظاهر فوق القايمة.
///
/// التست ده مش بيعرف حاجة عن «مكالمة جديدة» خالص، فبيشتغل زي ما هو على
/// البيزلاين وعلى الباتش: الفرق بين الصورتين هو إجراء الهيدر اللي اتضاف،
/// وده اللي بيثبت إن المسار الجديد اتضاف والقديم فضل.
///
/// معزول: مفيش `flutter run`، مفيش شبكة، والسجل جه من repository وهمي
/// محقون — مفيش Supabase ولا `CallService`.
class _FakeCallRepository extends CallRepository {
  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      _calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      const <String, String>{'p1': 'سارة', 'p2': 'منى', 'p3': 'كريم'};
}

CallSession _call({
  required String id,
  required String peerId,
  required CallStatus status,
  required bool outgoing,
  required DateTime at,
  int? duration,
}) =>
    CallSession(
      id: id,
      chatId: 'chat-$peerId',
      callerId: outgoing ? 'me' : peerId,
      calleeId: outgoing ? peerId : 'me',
      status: status,
      startedAt: at,
      durationSeconds: duration,
    );

final DateTime _now = DateTime(2026, 12, 28, 20, 0);

final List<CallSession> _calls = <CallSession>[
  _call(
    id: '1',
    peerId: 'p1',
    status: CallStatus.missed,
    outgoing: false,
    at: _now.subtract(const Duration(minutes: 8)),
  ),
  _call(
    id: '2',
    peerId: 'p2',
    status: CallStatus.ended,
    outgoing: true,
    at: _now.subtract(const Duration(hours: 3)),
    duration: 83,
  ),
  _call(
    id: '3',
    peerId: 'p3',
    status: CallStatus.ended,
    outgoing: false,
    at: _now.subtract(const Duration(days: 1)),
    duration: 245,
  ),
];

/// خطوط الرندر: أيقونات Material، وخط عربي حقيقي من خطوط الجهاز.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) {
    final icons = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final bytes = icons.readAsBytesSync();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
  for (final String path in <String>[
    '/usr/share/fonts/truetype/noto/NotoSansArabicUI-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf',
  ]) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await loader.load();
    break;
  }
}

void main() {
  // ساعة مثبّتة: الصف بيقارن بـ`DateTime.now()`، فالتست بيثبّت المرجع
  // عند ٢٢:٠٠ يوم ٢٠٢٦-١٢-٢٨ — كل تواريخ الفيكستشر بتقع «النهارده» أو
  // «أمس» بالنسبة للمرجع ده، فالتسمية ما بتعتمدش على ساعة الجهاز خالص.
  setUp(() {
    debugCallHistoryNow = DateTime(2026, 12, 28, 22, 0);
  });
  tearDown(() {
    debugCallHistoryNow = null;
  });

  testWidgets('رندر: تبويب المكالمات', (WidgetTester tester) async {
    await _loadFonts();
    SharedPreferences.setMockInitialValues(<String, Object>{
      // مفضّل واحد جاهز: قسم المفضلة بيظهر بالشريط مش بالعنوان لوحده.
      CallFavouritesStore.storageKey:
          '[{"peerId":"uid-sara","chatId":"chat-uid-sara","name":"سارة"}]',
    });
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
      home: CallHistoryScreen(
        repository: _FakeCallRepository(),
        // إذن الإشعارات محقون: البانر جزء من شكل التبويب لما الإذن مقفول،
        // ومش عايزين التست يقرا قناة منصة.
        notificationsAllowed: () async => false,
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/calls_tab_412.png'));
  });
}

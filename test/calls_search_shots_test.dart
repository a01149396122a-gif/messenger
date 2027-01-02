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
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// رندر golden لتبويب «المكالمات» مع البحث في الهيدر.
///
/// التست ده مصمم يشتغل على الشجرة قبل الباتش وبعده بنفس الكود: بيصوّر
/// الهيدر وهو مقفول، ولو لقى أيقونة البحث بيصوّرها كمان وهي مفتوحة وعلى
/// نتيجة مفلترة. الصورة المقفولة من الشجرتين هي المقارنة الحقيقية — الفرق
/// الوحيد بينها أيقونة البحث.
///
/// معزول: مفيش `flutter run`، مفيش شبكة، والسجل من repository وهمي.
class _FakeCallRepository extends CallRepository {
  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      _calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{
        'uid-sara': 'سارة',
        'uid-mona': 'منى',
        'uid-karim': 'كريم',
      };
}

final DateTime _now = DateTime(2026, 12, 28, 20, 0);

CallSession _call(String id, String peer, Duration ago,
        {bool outgoing = true, int? duration}) =>
    CallSession(
      id: id,
      chatId: 'chat-$peer',
      callerId: outgoing ? 'me' : peer,
      calleeId: outgoing ? peer : 'me',
      status: duration == null && !outgoing ? CallStatus.missed : CallStatus.ended,
      startedAt: _now.subtract(ago),
      durationSeconds: duration,
    );

final List<CallSession> _calls = <CallSession>[
  _call('1', 'uid-sara', const Duration(minutes: 8), outgoing: false),
  _call('2', 'uid-mona', const Duration(hours: 2), duration: 83),
  _call('3', 'uid-karim', const Duration(hours: 5), outgoing: false, duration: 245),
  _call('4', 'uid-sara', const Duration(days: 1), duration: 132),
];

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
    final loader = FontLoader('Cairo')
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await loader.load();
    break;
  }
}

void main() {
  // ساعة مثبّتة: الصف بيقارن بـ`DateTime.now()`، فالتست بيثبّت المرجع عند
  // ٢٢:٠٠ يوم ٢٠٢٦-١٢-٢٨ — كل تواريخ الفيكستشر بتقع «النهارده» أو «أمس»
  // بالنسبة للمرجع ده، فالتسمية ما بتعتمدش على ساعة الجهاز خالص.
  setUp(() {
    debugCallHistoryNow = DateTime(2026, 12, 28, 22, 0);
  });
  tearDown(() {
    debugCallHistoryNow = null;
  });

  testWidgets('رندر: تبويب المكالمات مع البحث', (WidgetTester tester) async {
    await _loadFonts();
    SharedPreferences.setMockInitialValues(<String, Object>{});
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
      home: CallHistoryScreen(repository: _FakeCallRepository()),
    ));
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/calls_search_closed_412.png'));

    // على الشجرة اللي قبل الباتش مفيش أيقونة بحث: بنصوّر المقفول وخلاص،
    // فالصورة المقفولة بتفضل قابلة للمقارنة في الشجرتين.
    final Finder searchButton = find.byTooltip('بحث في المكالمات');
    if (searchButton.evaluate().isEmpty) return;

    await tester.tap(searchButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سارة');
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/calls_search_open_412.png'));
  });
}

import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/settings/cache_diagnostics_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// زرار تشخيص الكاش: بيبان في وضع التطوير، **ومش بيتبني في release**،
/// وبيطبع اللي بيفرّق بين «مااتنداش» و«اتندى واترفض».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.debugResetWrites();
  });

  testWidgets('بيبان في وضع التطوير', (tester) async {
    expect(kReleaseMode, isFalse, reason: 'التستات بتشتغل في debug');
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: CacheDiagnosticsTile()),
    ));
    expect(find.text('تشخيص الكاش (تطوير)'), findsOneWidget);
  });

  testWidgets('الضغط بيعرض التقرير', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: CacheDiagnosticsTile()),
    ));
    await tester.tap(find.text('تشخيص الكاش (تطوير)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('saveCalls'), findsOneWidget);
    expect(find.textContaining('writeFailures'), findsOneWidget);
    expect(find.textContaining('cacheKeys'), findsOneWidget);
  });

  test('التقرير بيطبع العدّادات وأسباب الفشل وحجم المفاتيح', () async {
    LocalMessageStore.debugResetWrites();
    LocalMessageStore.currentUser = 'u1';
    final LocalMessageStore store = LocalMessageStore();
    LocalMessageStore.lastSaveSource = 'chat';
    await store.save('chat-1', const <ChatMessage>[]);
    expect(LocalMessageStore.saveCalls, greaterThan(0));

    final String report = await LocalMessageStore.debugReport();
    // ignore: avoid_print
    print('DIAG\n$report');
    expect(report, contains('saveCalls:'));
    expect(report, contains('lastSaveSource: chat'));
    expect(report, contains('cacheKeys:'));
    LocalMessageStore.currentUser = null;
  });

  test('الحارس في شاشة الإعدادات مربوط بـkReleaseMode', () {
    final String src =
        File('lib/features/settings/settings_screen.dart').readAsStringSync();
    expect(src.contains('if (!kReleaseMode)'), isTrue,
        reason: 'القسم مش بيتضاف في release');
    final String tile =
        File('lib/features/settings/cache_diagnostics_tile.dart')
            .readAsStringSync();
    expect(tile.contains('if (kReleaseMode) return const SizedBox.shrink();'),
        isTrue, reason: 'الويدجت نفسه بيترجع فاضي في release');
  });
}

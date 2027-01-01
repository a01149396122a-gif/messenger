// تدقيق شيت خيارات المحادثة في قائمة المحادثات: كل بند بيعمل إيه فعلًا.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<FakeRepository> _open(WidgetTester tester) async {
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat(), groupChat()],
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await _settle(tester);
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
        url: 'https://audit.supabase.co',
        anonKey: 'audit-anon-key',
      );
    } catch (_) {}
  });

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('شيت خيارات المحادثة', (tester) async {
    var repo = await _open(tester);
    await tester.longPress(find.text('سارة'));
    await _settle(tester);
    await tester.pumpAndSettle();
    final items = <String>[];
    for (final e in find.byType(ListTile).evaluate()) {
      final t = (e.widget as ListTile).title;
      if (t is Text && (t.data ?? '').isNotEmpty) items.add(t.data!);
    }
    // ignore: avoid_print
    print('CL|(البنود)|LIST|${items.join(' / ')}');
    for (final label in items) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      repo = await _open(tester);
      await tester.longPress(find.text('سارة'));
      await _settle(tester);
      await tester.pumpAndSettle();
      final target = find.text(label);
      if (target.evaluate().isEmpty) {
        // ignore: avoid_print
        print('CL|$label|ABSENT|');
        continue;
      }
      final before = repo.calls.length;
      String detail = '';
      try {
        await tester.tap(target.last, warnIfMissed: false);
        await _settle(tester);
      } catch (e) {
        // ignore: avoid_print
        print('CL|$label|THROW|${e.runtimeType}');
        continue;
      }
      final late = tester.takeException();
      final calls = repo.calls.sublist(before.clamp(0, repo.calls.length));
      if (late != null) detail = 'exc:${late.runtimeType}';
      // ignore: avoid_print
      print('CL|$label|${calls.isNotEmpty || detail.isEmpty ? 'EFFECT' : 'NO-EFFECT'}|calls:${calls.join(',')} $detail');
    }
  });
}

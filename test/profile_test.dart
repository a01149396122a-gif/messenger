import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('زرار كود الدعوة بيطلع كود وينسخه', (tester) async {
    final repo = FakeRepository();
    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments;
        if (args is Map && args['text'] is String) copied.add(args['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    // القايمة بقت أطول (أربع مجموعات بعناوين)، فالصف مش مبني غير لما
    // نوصل له بالسكرول — ListView بتتبني بالجزء الظاهر بس.
    await tester.scrollUntilVisible(
      find.text('اعمل كود دعوة'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعمل كود دعوة'));
    await tester.pumpAndSettle();

    expect(repo.calls.contains('createInvite'), isTrue);
    expect(find.text('ABCD2345'), findsOneWidget);

    await tester.tap(find.text('انسخ'));
    await tester.pumpAndSettle();
    expect(copied, contains('ABCD2345'));
  });

  testWidgets('ربط الرقم بيحوّله لبصمة قبل ما يتبعت', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    // كارت الأفاتار بقى أطول (أفاتار 120)، فبنمرّر للصف الأول.
    await tester.ensureVisible(find.text('رقم الموبايل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رقم الموبايل'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '01012345678');
    await tester.tap(find.text('اربط'));
    await tester.pumpAndSettle();

    expect(repo.calls.contains('setMyPhoneHash'), isTrue);
    // الرقم الخام مايتسجلش في أي نداء
    expect(repo.calls.any((c) => c.contains('01012345678')), isFalse);
  });

  testWidgets('سجل المكالمات ليه مدخل واضح في البروفايل', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('سجل المكالمات'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('سجل المكالمات'));
    await tester.pumpAndSettle();

    expect(find.byType(CallHistoryScreen), findsOneWidget);
  });
}

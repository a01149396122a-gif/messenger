// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بيخلي الاختبار يشيل الشاشة من الشجرة والديالوج لسه مفتوح — ده اللي
/// بيحصل لما المستخدم يرجع بضهره (أو الشاشة تتقفل) والتأكيد لسه على
/// الشاشة.
class _Host extends StatefulWidget {
  const _Host({super.key, required this.child});

  final Widget child;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool show = true;

  void hide() => setState(() => show = false);

  @override
  Widget build(BuildContext context) =>
      show ? widget.child : const SizedBox.shrink();
}

void main() {
  testWidgets('قفل الشاشة والديالوج مفتوح ما بيرميش setState بعد dispose',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final hostKey = GlobalKey<_HostState>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: _Host(
        key: hostKey,
        child: DataStorageScreen(repository: FakeRepository()),
      ),
    ));
    await tester.pumpAndSettle();

    final clearButton = find.text('امسح');
    await tester.scrollUntilVisible(
      clearButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(clearButton.first);
    await tester.pumpAndSettle();
    expect(find.text('تمسح الكاش؟'), findsOneWidget);

    // الشاشة بتتقفل والديالوج لسه مفتوح، وبعدين المستخدم يأكد.
    hostKey.currentState!.hide();
    await tester.pump();
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('امسح'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
  });

  testWidgets('شيل الرقم: قفل الشاشة والديالوج مفتوح ما بيرميش setState بعد dispose',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository()..phoneLinked = true;
    final hostKey = GlobalKey<_HostState>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: _Host(
        key: hostKey,
        child: ProfileScreen(
          repository: repo,
          auth: AuthService(),
          me: repo.me,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final row = find.text('رقم الموبايل');
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('تشيل رقمك؟'), findsOneWidget);

    hostKey.currentState!.hide();
    await tester.pump();
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('شيله'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
  });
}

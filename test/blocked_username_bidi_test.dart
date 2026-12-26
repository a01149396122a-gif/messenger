import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/ltr_text.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// علامة @ في قايمة المحظورين كانت بتطلع «qa_212b@»: السطر مش معزول، والنص
/// بيبدأ بحرف لاتيني فالمحرك بيحسب اتجاه السطر من أول حرف قوي ويحط علامة
/// الترقيم الطرفية على اليمين.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('@اسم المستخدم معزول LTR في قايمة المحظورين',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository();
    repo.blocked.add('qa_212b');

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: BlockedUsersScreen(repository: repo),
    ));
    await tester.pumpAndSettle();

    final Finder handle = find.byType(LtrText);
    expect(handle, findsOneWidget);
    final Text inner = tester.widget<Text>(
      find.descendant(of: handle, matching: find.byType(Text)),
    );
    expect(inner.data, '\u2066@qa_212b\u2069',
        reason: 'الاسم لازم يتلف بعزل LTR (U+2066 … U+2069)');
  });
}

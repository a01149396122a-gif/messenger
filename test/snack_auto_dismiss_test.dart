import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_snack.dart';
import 'package:messenger/theme/app_theme.dart';

/// رسالة فيها action كانت بتفضل على الشاشة للأبد لأن SnackBar.persist
/// بيبقى true تلقائيًا مع الـaction.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الرسالة بتختفي لوحدها بعد 6 ثواني', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showChatSnack(
                context,
                'الإذن مرفوض — افتح إعدادات المتصفح واسمح بالميك',
                bottomInset: 72,
                actionLabel: 'الإعدادات',
              ),
              child: const Text('وريني'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('وريني'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('الإذن مرفوض — افتح إعدادات المتصفح واسمح بالميك'),
        findsOneWidget);

    // بعد 8 ثواني (6 مدة + أنيميشن الخروج).
    await tester.pump(const Duration(seconds: 8)); // design-lint: ok
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsNothing,
        reason: 'الرسالة لسه ظاهرة بعد 8 ثواني');
  });
}

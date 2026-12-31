import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/new_password_dialog.dart';

/// العيب اللي التست ده بيحرسه: دايلوج «تغيير كلمة السر» كان حقل واحد،
/// والدوس على «حفظ» وهو فاضي بيقفل الدايلوج من غير رسالة. النتيجة إن
/// المستخدم يقفل الدايلوج وهو مش عارف إذا اتغيّرت ولا لأ.
void main() {
  Future<String?> pumpDialog(WidgetTester tester) async {
    String? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  returned = await showNewPasswordDialog(context);
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    return returned;
  }

  testWidgets('فاضي: الحفظ متعطّل والدايلوج ما بيقفلش', (
    WidgetTester tester,
  ) async {
    await pumpDialog(tester);

    expect(find.text('تغيير كلمة السر'), findsOneWidget);

    final TextButton save = tester.widget<TextButton>(
      find.byKey(const ValueKey<String>('new-password-save')),
    );
    expect(save.onPressed, isNull, reason: 'الحفظ لازم يكون متعطّل وهو فاضي');

    // الرسالة اللي بتقول الشرط موجودة من الأول.
    expect(find.textContaining('حروف'), findsOneWidget);

    // ومحاولة الدوس ما بتعملش حاجة.
    await tester.tap(
      find.byKey(const ValueKey<String>('new-password-save')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('تغيير كلمة السر'), findsOneWidget);
  });

  testWidgets('مش متطابقين: رسالة خطأ والدايلوج بيفضل مفتوح', (
    WidgetTester tester,
  ) async {
    await pumpDialog(tester);

    await tester.enterText(
      find.byKey(const ValueKey<String>('new-password')),
      'secret12',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('new-password-confirm')),
      'secret2',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('new-password-save')));
    await tester.pumpAndSettle();

    expect(find.textContaining('مش زي بعض'), findsOneWidget);
    expect(find.text('تغيير كلمة السر'), findsOneWidget);
  });

  testWidgets('أقصر من الحد: رسالة والدايلوج بيفضل مفتوح', (
    WidgetTester tester,
  ) async {
    await pumpDialog(tester);

    await tester.enterText(
      find.byKey(const ValueKey<String>('new-password')),
      '123',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('new-password-confirm')),
      '123',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('new-password-save')));
    await tester.pumpAndSettle();

    expect(find.textContaining('حروف على الأقل'), findsOneWidget);
    expect(find.text('تغيير كلمة السر'), findsOneWidget);
  });

  testWidgets('صحيح: الدايلوج بيقفل ويرجّع كلمة السر', (
    WidgetTester tester,
  ) async {
    String? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  returned = await showNewPasswordDialog(context);
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('new-password')),
      'secret12',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('new-password-confirm')),
      'secret12',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('new-password-save')));
    await tester.pumpAndSettle();

    expect(find.text('تغيير كلمة السر'), findsNothing);
    expect(returned, 'secret12');
  });
}

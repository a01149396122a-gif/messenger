// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('فشل الإضافة بيقول عربي عام، مش نص السيرفر الخام',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository()
      ..addContactError = const PostgrestException(
        message: 'duplicate key value violates unique constraint "contacts_pkey"',
        code: '23505',
      );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: PrivacyContactsScreen(repository: repo),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ضيف باسم المستخدم'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'sara');
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('duplicate key value'),
      findsNothing,
      reason: 'نص Postgres الخام مش المفروض يوصل للمستخدم',
    );
    // التصنيف بقى أدق: خطأ 23505 = مكرر، مش «التغيير متحفظش» العام.
    expect(find.textContaining('مضاف بالفعل'), findsOneWidget);
  });
}

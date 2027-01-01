import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// ١) أرقام وهمية زي «0000000000» كانت بتتحفظ وتتعرض «+00000000».
/// ٢) شيل جهة اتصال كان بضغطة واحدة من غير تأكيد، بينما حذف المجموعة بيسأل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('تحقق الرقم', () {
    test('أرقام كلها أصفار مرفوضة', () {
      expect(ContactMatchService.normalizeE164('0000000000'), isNull);
      expect(ContactMatchService.normalizeE164('+0000000000'), isNull);
      expect(ContactMatchService.normalizeE164('00000000'), isNull);
    });

    test('الأرقام الحقيقية لسه بتتحول صح', () {
      expect(ContactMatchService.normalizeE164('01012345678'), '+201012345678');
      expect(ContactMatchService.normalizeE164('+201012345678'), '+201012345678');
      expect(ContactMatchService.normalizeE164('00201012345678'),
          '+201012345678');
    });

    test('المصري المحلي بكل بادئاته لسه شغال (أهم مسار للمستخدم)', () {
      // ٠١٠ / ٠١١ / ٠١٢ / ٠١٥ — كلها لازم تطلع +٢٠ وبعدها الرقم من غير الصفر.
      expect(ContactMatchService.normalizeE164('01012345678'), '+201012345678');
      expect(ContactMatchService.normalizeE164('01112345678'), '+201112345678');
      expect(ContactMatchService.normalizeE164('01212345678'), '+201212345678');
      expect(ContactMatchService.normalizeE164('01512345678'), '+201512345678');
      // بمسافات وشرطات زي ما الناس بتكتبها.
      expect(ContactMatchService.normalizeE164('0101 234 5678'),
          '+201012345678');
      expect(ContactMatchService.normalizeE164('010-1234-5678'),
          '+201012345678');
    });
  });

  testWidgets('شيل جهة اتصال بيسأل الأول', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository();
    repo.privacyContacts.add(const AppUser(
      id: 'p1',
      username: 'qa_212b',
      displayName: 'QA',
      onboarded: true,
    ));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: PrivacyContactsScreen(repository: repo),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('شيل QA من القائمة'));
    await tester.pumpAndSettle();

    expect(find.text('تشيل جهة الاتصال؟'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('removePrivacyContact')),
        isEmpty, reason: 'مجرد فتح الحوار مايشيلش حد');

    await tester.tap(find.text('شيلها'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('removePrivacyContact')),
        isNotEmpty);
  });
}

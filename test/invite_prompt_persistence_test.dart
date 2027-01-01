import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/auth/invite_code_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('«بعدين» بيتحفظ في الجهاز ولكل مستخدم لوحده', () async {
    expect(await invitePromptDismissed('u1'), isFalse);
    await markInvitePromptDismissed('u1');
    expect(await invitePromptDismissed('u1'), isTrue);
    // مستخدم تاني على نفس الجهاز: الشاشة لسه بتظهر له.
    expect(await invitePromptDismissed('u2'), isFalse);
  });

  test('القيمة بتفضل بعد إعادة التحميل', () async {
    await markInvitePromptDismissed('u1');
    // نفس التخزين بعد «reload»: قراءة جديدة من prefs.
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(await invitePromptDismissed('u1'), isTrue);
  });
}

// سبب الملف: عيبان في التغذية الراجعة لشاشات الدخول/الخروج.
// 1) رسالة فشل الدخول كانت بتفضل على الشاشة بعد ما المستخدم يصلّح الحقل —
//    الرسالة بتتكلم عن محاولة قديمة واللي قدامه بقى صح.
// 2) «تسجيل الخروج» من قايمة المحادثات كان بينادي signOut() من غير catch،
//    فلو الشبكة قطعت الشاشة بتفضل على المحادثات من غير أي إشارة — المستخدم
//    بيفتكر إنه خرج وهو لسه داخل. الاتنين لازم يفضلوا ظاهرين/متشالين صح.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

class _FailingAuth extends AuthService {
  @override
  User? get currentUser => null;

  @override
  Future<AuthResponse> signIn(String email, String password) async {
    throw AuthException('Invalid login credentials');
  }
}

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('رسالة فشل الدخول بتتشال أول ما المستخدم يعدّل', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(SignInScreen(auth: _FailingAuth())));
    await tester.pumpAndSettle();

    const String expected = 'الإيميل أو كلمة السر غلط.';
    await tester.enterText(find.byType(TextFormField).at(0), 'a@b.co');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.pumpAndSettle();
    await tester.tap(find.text('دخول').last);
    await tester.pumpAndSettle();
    expect(find.text(expected), findsOneWidget,
        reason: 'المحاولة الفاشلة لازم تورّي رسالة');

    await tester.enterText(find.byType(TextFormField).at(1), 'secret1234');
    await tester.pumpAndSettle();
    expect(find.text(expected), findsNothing,
        reason: 'أول تعديل بيشيل رسالة المحاولة القديمة');
  });

  testWidgets('فشل الخروج بيقول للمستخدم، مش بيسيب الشاشة ساكتة',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final FakeRepository repo =
        FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(_wrap(ChatListScreen(
      repository: repo,
      auth: _FailingAuth(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
      onSignOut: () async => throw StateError('network down'),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج').last);
    await tester.pumpAndSettle();

    expect(find.text('الخروج مكملش. جرّب تاني.'), findsOneWidget,
        reason: 'فشل الخروج لازم يبقى ظاهر للمستخدم');
  });
}

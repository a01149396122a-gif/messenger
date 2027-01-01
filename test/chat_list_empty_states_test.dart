import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_lists_prefs.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// رسالة الفراغ في قايمة المحادثات لازم تقول **نفس** اللي الشريحة بتقوله.
///
/// العيب اللي الملف ده بيحرسه: فلتر «غير مقروءة» فاضي كان عنوانه بيقول
/// عكس المعنى («مفيش حاجة مقروءة») والسطر التحتي «كل رسايلك اتقريت» —
/// عنوانين بيتخانقوا. القاعدة: عنوان الفراغ = اسم الشريحة + «مفيش».
///
/// flutter test test/chat_list_empty_states_test.dart

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 60));
  }
}

Future<void> _pumpList(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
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

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'voice_hint_seen_v1': true,
    });
    ChatListsPrefs.instance.chips.value = <ChatListChip>[
      ChatListChip.unread,
      ChatListChip.favourites,
      ChatListChip.groups,
    ];
  });

  testWidgets('«غير مقروءة» فاضية: العنوان بيقول «غير مقروءة» مش العكس',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await _pumpList(tester, repo);

    await tester.tap(find.text('غير مقروءة'));
    await _settle(tester);

    expect(find.text('مفيش حاجة غير مقروءة'), findsOneWidget);
    expect(find.text('مفيش حاجة مقروءة'), findsNothing);
    await _close(tester);
  });

  testWidgets('«المفضلة» فاضية: العنوان فيه كلمة المفضلة',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await _pumpList(tester, repo);

    await tester.tap(find.text('المفضلة'));
    await _settle(tester);

    expect(find.text('مفيش محادثات في المفضلة'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('«المجموعات» فاضية: العنوان بيقول مجموعات',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await _pumpList(tester, repo);

    await tester.tap(find.text('المجموعات'));
    await _settle(tester);

    expect(find.text('مفيش مجموعات'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('حساب جديد (صفر محادثات) + «غير مقروءة»: حالة الشريحة هي اللي تظهر',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[]);
    await _pumpList(tester, repo);

    await tester.tap(find.text('غير مقروءة'));
    await _settle(tester);

    expect(find.text('مفيش حاجة غير مقروءة'), findsOneWidget);
    expect(find.text('مفيش محادثات لسه'), findsNothing);
    await _close(tester);
  });

  testWidgets('حساب جديد + شريحة «الكل»: الحالة العامة هي اللي تظهر',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[]);
    await _pumpList(tester, repo);

    expect(find.text('مفيش محادثات لسه'), findsOneWidget);
    await _close(tester);
  });
}

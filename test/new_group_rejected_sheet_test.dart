// «ضفت عضو وما اتضافش»: السيرفر بيشيل الأعضاء اللي إعدادات خصوصيتهم بتمنع
// الإضافة (`can_add_to_group`) **في صمت**، فالمجموعة بتتعمل ناقصة والمنشئ
// فاكر إنها كاملة. الشاشة بتقارن اللي اتحط باللي اتحفظ وتقول مين ناقص.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const List<ContactMatch> _contacts = <ContactMatch>[
  ContactMatch(
      userId: 'u-sara', username: 'sara', displayName: 'سارة', contactName: 'سارة'),
  ContactMatch(
      userId: 'u-omar', username: 'omar', displayName: 'عمر', contactName: 'عمر'),
];

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

Future<FakeRepository> _createGroup(
  WidgetTester tester, {
  Set<String> rejected = const <String>{},
}) async {
  final FakeRepository repo = FakeRepository()
    ..rejectedMemberIds.addAll(rejected);
  await tester.pumpWidget(_app(NewGroupScreen(
    repository: repo,
    me: repo.me,
    contactsLoader: (_) async => _contacts,
  )));
  await tester.pumpAndSettle();
  await tester.tap(find.text('سارة'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('عمر'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('new-group-next')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, 'شلة الشغل');
  await tester.tap(find.text('إنشاء المجموعة'));
  // مش pumpAndSettle: زرار الإنشاء بيعرض لودر متحرك طول النداء.
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('عضو اترفض: الشيت بيقول اسمه', (WidgetTester tester) async {
    await _createGroup(tester, rejected: <String>{'u-omar'});

    expect(find.text('تم إنشاء المجموعة'), findsOneWidget);
    final Finder bodyFinder = find.textContaining('لم يُضَف: عمر');
    expect(bodyFinder, findsOneWidget, reason: 'المستخدم ما اتعرفش مين ناقص');
    final String body = tester.widget<Text>(bodyFinder).data ?? '';
    expect(body.contains('سارة'), isFalse,
        reason: 'سارة اتضافت — ممنوع تتحسب ناقصة');
    expect(find.text('حسناً'), findsOneWidget);
    expect(find.text('إرسال رابط دعوة'), findsOneWidget);
  });

  testWidgets('كل الأعضاء اترفضوا: نص «بك وحدك»', (WidgetTester tester) async {
    await _createGroup(tester, rejected: <String>{'u-sara', 'u-omar'});

    expect(find.text('تم إنشاء المجموعة'), findsOneWidget);
    expect(find.textContaining('بك وحدك'), findsOneWidget);
    expect(find.textContaining('لم يُضَف:'), findsNothing);
  });

  testWidgets('مفيش رفض: مفيش شيت', (WidgetTester tester) async {
    await _createGroup(tester);

    expect(find.text('تم إنشاء المجموعة'), findsNothing);
  });

  testWidgets('الشيت ما بيتقفلش بالضغط برّه', (WidgetTester tester) async {
    await _createGroup(tester, rejected: <String>{'u-omar'});
    expect(find.text('تم إنشاء المجموعة'), findsOneWidget);

    // ضغطة برّه الشيت: القايمة بتفضل.
    await tester.tapAt(const Offset(10, 10));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('تم إنشاء المجموعة'), findsOneWidget,
        reason: 'الشيت اتقفل بالضغط برّه — المستخدم ممكن يفوّت مين ناقص');
  });
}

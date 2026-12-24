import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/report/report_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// البند ٧: شاشة الإبلاغ عن رسالة/شخص/مجموعة.
///
/// كل بند هنا لازم يتحفظ فعلًا: السبب بيوصل للريبو، والزرار مقفول قبل
/// الاختيار، والفشل بيقول سببه، والمكرر بيقول «سبق»، والحظر/المغادرة
/// بينادوا الريبو مش بيعملوا نافيجيت وخلاص.
Future<FakeRepository> _pump(
  WidgetTester tester, {
  ReportSubject subject = ReportSubject.user,
  bool canBlock = false,
  bool canLeave = false,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final FakeRepository repo = FakeRepository();
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ReportScreen(
      repository: repo,
      subject: subject,
      subjectId: subject == ReportSubject.chat ? 'chat-1' : 'friend',
      chatId: 'chat-1',
      subjectName: subject == ReportSubject.chat ? 'الشلة' : 'سارة',
      canBlock: canBlock,
      canLeave: canLeave,
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

/// بيضغط «إبلاغ» في الشاشة، وبعدها «إبلاغ» في حوار التأكيد.
Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'إبلاغ'));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text('إبلاغ'),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الأسباب كلها ظاهرة، و«إبلاغ» مقفول قبل ما تختار', (tester) async {
    await _pump(tester);

    for (final String reason in <String>[...reportReasons, 'سبب آخر']) {
      expect(find.text(reason), findsOneWidget, reason: 'السبب «$reason»');
    }
    final FilledButton button =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'إبلاغ'));
    expect(button.onPressed, isNull, reason: 'مفيش سبب = مفيش إرسال');
  });

  testWidgets('اختيار سبب وتأكيد: البلاغ بيتبعت بالنوع والسبب الصح',
      (tester) async {
    final FakeRepository repo = await _pump(tester);

    await tester.tap(find.text('احتيال أو نصب'));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(repo.calls,
        contains('reportContent:user:friend:chat-1:احتيال أو نصب'));
    expect(find.text('تم إرسال البلاغ'), findsOneWidget);
  });

  testWidgets('«سبب آخر» من غير كتابة مابيبعتش، وبنص بيتبعت النص',
      (tester) async {
    final FakeRepository repo = await _pump(tester);

    await tester.tap(find.text('سبب آخر'));
    await tester.pumpAndSettle();
    final FilledButton disabled =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'إبلاغ'));
    expect(disabled.onPressed, isNull, reason: '«أخرى» محتاجة نص');

    await tester.enterText(find.byType(TextField), 'بيبيع منتجات مقلدة');
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(repo.calls,
        contains('reportContent:user:friend:chat-1:بيبيع منتجات مقلدة'));
  });

  testWidgets('فشل الإرسال: السبب بيظهر والزرار لسه شغال (إعادة محاولة)',
      (tester) async {
    final FakeRepository repo = await _pump(tester);
    repo.reportFailure = Exception('SocketException: no network');

    await tester.tap(find.text('محتوى مزعج أو سبام'));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(find.text('تم إرسال البلاغ'), findsNothing,
        reason: 'مفيش تأكيد كاذب لما الإرسال يفشل');
    final FilledButton retry =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'إبلاغ'));
    expect(retry.onPressed, isNotNull);

    // الشبكة رجعت: نفس البلاغ بيتبعت.
    repo.reportFailure = null;
    await _confirm(tester);
    expect(find.text('تم إرسال البلاغ'), findsOneWidget);
  });

  testWidgets('بلاغ مكرر (23505) بيقول «سبق إنك بلّغت»', (tester) async {
    final FakeRepository repo = await _pump(tester);
    repo.reportFailure =
        Exception('PostgrestException: 23505 duplicate key value');

    await tester.tap(find.text('إساءة أو كراهية'));
    await tester.pumpAndSettle();
    await _confirm(tester);

    expect(find.text('سبق إنك بلّغت عن ده'), findsOneWidget);
    expect(find.text('تم إرسال البلاغ'), findsNothing);
  });

  testWidgets('بعد الإبلاغ: الحظر بينادي الريبو فعلًا', (tester) async {
    final FakeRepository repo = await _pump(tester, canBlock: true);

    await tester.tap(find.text('محتوى مزعج أو سبام'));
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(find.text('احظر سارة'), findsOneWidget);

    await tester.tap(find.text('احظر سارة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('blockUser:friend'));
    expect(find.text('الشخص اتحظر'), findsOneWidget);
  });

  testWidgets('بعد الإبلاغ عن مجموعة: المغادرة بتنادي الريبو', (tester) async {
    final FakeRepository repo =
        await _pump(tester, subject: ReportSubject.chat, canLeave: true);

    await tester.tap(find.text('محتوى غير قانوني'));
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(find.text('اخرج من المجموعة'), findsOneWidget);

    await tester.tap(find.text('اخرج من المجموعة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('leaveChat:chat-1'));
    expect(find.text('خرجت من المجموعة'), findsOneWidget);
  });
}

// «مقفول» لكل نوع إشعار: المستخدم يقدر يقفل نوع لوحده، والنوع المقفول
// مابيعملش إشعار خالص — لا عرض، ولا صوت، ولا اهتزاز.
//
// قبل كده كان فيه «صامت» و«باهت» بس، والاتنين لسه بيسلّموا الإشعار، فمكانش
// ينفع تقفل ضوضاء نوع من غير ما تقفل الإشعارات كلها.
//
// flutter test test/audit/notification_category_off_test.dart
// ignore_for_file: deprecated_member_use
// نفس تنبيه استيراد material.dart الموجود في كل ملفات التستات في الريبو.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/notification_alerts.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/notifications/notification_presenter.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}

/// بيفتح شيت شكل الإشعار لصف نوع معيّن.
Future<void> _openSheetFor(WidgetTester tester, String rowLabel) async {
  await tester.tap(find.text(rowLabel).last);
  await _settle(tester);
}

/// الاختيارات المعروضة جوه الشيت نفسه (الصفوف برّه شيت مش ListTile).
Finder _sheetOption(String label) => find.descendant(
      of: find.byType(ListTile),
      matching: find.text(label),
    );

/// شاشة الإشعارات على مقاس بيبني الصفحة كلها.
Future<void> _pumpSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const NotificationsSettingsScreen(),
  ));
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// اللي اتعرض فعلًا على الباك-إند، عشان نقيس السلوك مش القيمة المحفوظة.
  final List<MessageNotificationPayload> presented =
      <MessageNotificationPayload>[];

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    NotificationAlertStore.instance.reset();
    presented.clear();
    NotificationService.instance.debugPresentOverride =
        (MessageNotificationPayload payload) async {
      presented.add(payload);
      return const PresentOutcome(PresentOutcomeKind.posted);
    };
  });

  tearDown(() {
    NotificationService.instance.debugPresentOverride = null;
  });

  test('«مقفول» على الرسايل بيمنع الإشعار خالص', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.off);

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c1', title: 'نور', body: 'أهلاً');

    expect(presented, isEmpty, reason: 'النوع مقفول — مفيش عرض');
    expect(shown, isFalse);
  });

  test('«صامت» لسه بيسلّم من غير صوت — السلوك القديم محفوظ', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.silent);

    await NotificationService.instance
        .debugShow(chatId: 'c1', title: 'نور', body: 'أهلاً');

    expect(presented, hasLength(1));
    expect(presented.single.playSound, isFalse);
    expect(presented.single.vibrate, isFalse);
  });

  test('«مقفول» على المجموعات مش بيقفل الرسايل', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.group, NotificationAlert.off);

    await NotificationService.instance
        .debugShow(chatId: 'g1', title: 'فريق', body: 'اجتماع', isGroup: true);
    expect(presented, isEmpty);

    await NotificationService.instance
        .debugShow(chatId: 'c1', title: 'نور', body: 'أهلاً');
    expect(presented, hasLength(1), reason: 'الرسايل مالهاش علاقة بالمجموعات');
  });

  test('«مقفول» على الرسايل مش بيقفل المجموعات', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.off);

    await NotificationService.instance
        .debugShow(chatId: 'g1', title: 'فريق', body: 'اجتماع', isGroup: true);

    expect(presented, hasLength(1));
  });

  test('الرجوع من «مقفول» لـ«صوت واهتزاز» بيرجّع الإشعار', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.off);
    await NotificationService.instance
        .debugShow(chatId: 'c1', title: 'نور', body: 'أهلاً');
    expect(presented, isEmpty);

    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.loud);
    await NotificationService.instance
        .debugShow(chatId: 'c1', title: 'نور', body: 'أهلاً');

    expect(presented, hasLength(1));
  });

  test('المعاينة الفورية مش بتعرض حاجة والنوع مقفول', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.off);

    final bool shown =
        await NotificationService.instance.previewAlert(NotificationKind.message);

    expect(presented, isEmpty);
    expect(shown, isFalse);

    await NotificationAlertStore.instance
        .set(NotificationKind.message, NotificationAlert.loud);
    final bool shownAgain =
        await NotificationService.instance.previewAlert(NotificationKind.message);

    expect(presented, hasLength(1));
    expect(shownAgain, isTrue);
  });

  test('«مقفول» بيتحفظ وبيرجع بعد إعادة تحميل الإعدادات', () async {
    await NotificationAlertStore.instance
        .set(NotificationKind.status, NotificationAlert.off);

    // إعادة تحميل من التخزين زي ما بيحصل عند فتح التطبيق.
    NotificationAlertStore.instance.reset();
    expect(NotificationAlertStore.instance.valueOf(NotificationKind.status),
        NotificationAlert.loud);
    await NotificationAlertStore.instance.load();

    expect(NotificationAlertStore.instance.valueOf(NotificationKind.status),
        NotificationAlert.off);
  });

  // «مقفول» بيتعرض بس على الأنواع اللي ليها مسار تسليم حقيقي. الأربع
  // اختبارات دي بتمسك الاتجاهين: موجود للرسايل والمجموعات، ومش موجود
  // للمكالمات والحالات — لو حد رجّع الاختيار لنوع مش بينفّذه، الاختبار
  // بيرجع يفشل.
  testWidgets('«مقفول» معروض على صف الرسايل', (tester) async {
    await _pumpSettings(tester);
    await _openSheetFor(tester, 'الرسايل');

    expect(_sheetOption('مقفول'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(4));
  });

  testWidgets('«مقفول» معروض على صف المجموعات', (tester) async {
    await _pumpSettings(tester);
    await _openSheetFor(tester, 'المجموعات');

    expect(_sheetOption('مقفول'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(4));
  });

  testWidgets('«مقفول» مش معروض على صف المكالمات', (tester) async {
    await _pumpSettings(tester);
    await _openSheetFor(tester, 'المكالمات');

    expect(_sheetOption('مقفول'), findsNothing,
        reason: 'المكالمة الواردة بتظهر من CallKit، فالصف مش بينفّذ «مقفول»');
    // والاختيارات القديمة زي ما هي، مفيش حاجة اتشالت.
    expect(find.byType(ListTile), findsNWidgets(3));
    expect(_sheetOption('صوت واهتزاز'), findsOneWidget);
    expect(_sheetOption('صامت'), findsOneWidget);
    expect(_sheetOption('باهت'), findsOneWidget);
  });

  testWidgets('«مقفول» مش معروض على صف الحالات', (tester) async {
    await _pumpSettings(tester);
    await _openSheetFor(tester, 'الحالات');

    expect(_sheetOption('مقفول'), findsNothing,
        reason: 'مفيش مسار تسليم للحالات في البناء ده');
    expect(find.byType(ListTile), findsNWidgets(3));
    expect(_sheetOption('صوت واهتزاز'), findsOneWidget);
    expect(_sheetOption('صامت'), findsOneWidget);
    expect(_sheetOption('باهت'), findsOneWidget);
  });

  testWidgets('من الشاشة: اختيار «مقفول» بيتحفظ ومابيعرضش معاينة',
      (tester) async {
    await _pumpSettings(tester);

    // صف «الرسايل» تحت عنوان «شكل كل نوع».
    await _openSheetFor(tester, 'الرسايل');
    expect(_sheetOption('مقفول'), findsOneWidget,
        reason: 'الاختيار الجديد لازم يبان');

    await tester.tap(_sheetOption('مقفول'));
    await _settle(tester);

    expect(NotificationAlertStore.instance.valueOf(NotificationKind.message),
        NotificationAlert.off);
    expect(presented, isEmpty, reason: 'نوع مقفول — مفيش معاينة تتعرض');
  });
}

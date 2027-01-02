import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_list_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// ٤٠٣ على قراءة القايمة: الكاش يتعرض، **وبيقول إنه قديم**.
///
/// العيب: `_error` كان بيترسم بس لما مفيش قايمة خالص (`_error != null &&
/// chats == null`). مع كاش موجود كان الخطأ بيتخزن ومش بيظهر — قايمة ثابتة
/// مش بتتحدّث ومفيش أي إشارة.
///
/// التأكيد القديم كان بيقرا نص `chat_list_screen.dart`: `contains('if
/// (_error != null)')`. الشرط القديم المعطوب (`if (_error != null && chats
/// == null)`) **بيحتوي نفس النص بالحرف**، فالتست كان بيفضل أخضر والعيب
/// راجع. هنا بنفتح الشاشة بمستودع بيرمي ٤٠٣ وكاش موجود، ونقرا اللي
/// المستخدم بيشوفه.
///
/// flutter test test/chat_list_stale_banner_test.dart

/// الشاشة بتقرا الكاش بـ`compute` (isolate تاني). جوّه `testWidgets` الزمن
/// مزيّف، فالعزل مايردّش أبدًا والتحميل يعلّق — بنسيب الزمن الحقيقي يشتغل
/// شوية في `runAsync` وبعدها بنرسم.
///
/// بنلفّ لحد ما الشرط يتحقق بدل مدة ثابتة: العزل بيردّ في وقت متغيّر، ومدة
/// ثابتة بتخلّي التست يفشل على ماكينة مشغولة.
Future<void> _settleUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (done()) return;
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
  }
  await tester.pump(const Duration(milliseconds: 200));
}

/// تفريغ الشاشة وتصفية المؤقتات المعلّقة (نفس الطريقة في
/// chat_list_empty_states_test.dart).
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 60));
  }
}

Future<FakeRepository> _pump(WidgetTester tester, bool Function() done) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
  )..loadChatsError = Exception('permission denied for table chat_list');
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
  await _settleUntil(tester, done);
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // الشاشة بتسمع على app_links وقت الفتح. البلجن مش مسجّل في التست،
  // و`runAsync` بتخلي النداء الحقيقي يوصل للمنصة فبيرمي
  // MissingPluginException ويفشّل التست. بنحط قناة ساكتة بدله.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/events'),
      (MethodCall call) async => null,
    );
  });

  setUpAll(() async {
    // قبل `Supabase.initialize`: هي اللي بتبدأ سماع app_links للـdeep links،
    // ولو القناة مش مسجّلة بيرمي MissingPluginException ويفشّل التست.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/events'),
      (MethodCall call) async => null,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
        url: 'https://audit.supabase.co',
        anonKey: 'audit-anon-key',
      );
    } catch (_) {}
  });

  testWidgets('٤٠٣ مع كاش: الشريط بيظهر وبقول السبب وفيه «تحديث»',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // الكاش بيتكتب على isolate تاني (`compute`)، وجوّه `testWidgets`
    // الزمن مزيّف فالعزل مايردّش أبدًا — بنكتبه في `runAsync`.
    await tester.runAsync(
        () => ChatListCache.instance.save('me', <ChatSummary>[directChat()]));

    final FakeRepository repo = await _pump(
        tester, () => find.byIcon(Icons.sync_problem_rounded).evaluate().isNotEmpty);

    // الشريط نفسه — مش بس إن نصه موجود في الملف.
    expect(find.byIcon(Icons.sync_problem_rounded), findsOneWidget,
        reason: 'الشريط لازم يترسم مع كاش موجود كمان');
    expect(find.textContaining('مش مسموح بقراءة قايمة المحادثات'), findsOneWidget,
        reason: 'السبب بيتقال بنفسه، مش «حصل خطأ»');
    expect(find.widgetWithText(TextButton, 'تحديث'), findsOneWidget);

    // والكاش لسه معروض تحت الشريط: القايمة مابتختفيش.
    expect(find.text('آخر رسالة'), findsOneWidget,
        reason: 'المستخدم بيشوف اللي محفوظ، والشريط بيقول إنه قديم');

    // والزر بيعيد المحاولة فعلاً.
    final int before = repo.calls.where((String c) => c.startsWith('loadChats')).length;
    await tester.tap(find.widgetWithText(TextButton, 'تحديث'));
    await _settleUntil(
        tester,
        () => repo.calls.where((String c) => c.startsWith('loadChats')).length >
            before);
    final int after = repo.calls.where((String c) => c.startsWith('loadChats')).length;
    expect(after, greaterThan(before), reason: '«تحديث» بيعيد قراءة القايمة');

    await _close(tester);
  });

  testWidgets('من غير كاش: شاشة الخطأ الكاملة بتقول نفس السبب',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final FakeRepository repo = await _pump(
        tester, () => find.text('جرّب تاني').evaluate().isNotEmpty);

    expect(find.byIcon(Icons.sync_problem_rounded), findsNothing,
        reason: 'مفيش كاش تعرضه، فمفيش شريط فوق قايمة');
    expect(find.textContaining('مش مسموح بقراءة قايمة المحادثات'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'تحديث'), findsNothing);
    expect(find.text('جرّب تاني'), findsOneWidget,
        reason: 'شاشة الخطأ الكاملة بزر إعادة المحاولة');

    await _close(tester);
  });
}

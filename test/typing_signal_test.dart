import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/data/typing_service.dart';
import 'package:messenger/data/wall_clock.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// إشارة «بيكتب…»: العميل لازم يبعتها وقت الكتابة، مرة كل ٣ ثواني بالكتير.
///
/// الفحص على ٣٣٨ رصد الشبكة وما لقاش أي `send_typing`، والسيرفر سليم.
/// الملف ده بيثبت السلوك على مستوى الشاشة: حرف → إشارة، حرف تاني في أقل من
/// ٣ ثواني → مفيش، وبعد ٣ ثواني → إشارة تانية. ومحادثة للقراءة بس → ولا
/// إشارة.
///
/// flutter test test/typing_signal_test.dart

class _Granted implements PermissionGateway {
  const _Granted();
  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openNotificationSettings() async {}
  @override
  Future<bool> openAutostartSettings() async => false;
  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;
  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => true;
  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<FakeRepository> _open(
  WidgetTester tester, {
  bool readOnly = false,
}) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
      ],
    },
  );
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
    home: ChatScreen(
      repository: repo,
      me: repo.me,
      chat: readOnly
          // `canWrite` = الدور مش reader.
          ? ChatSummary(
              id: 'chat-1',
              type: ChatType.direct,
              title: '',
              myRole: ChatRole.reader,
              seq: 3,
              members: directChat().members,
            )
          : directChat(),
      permissionService: PermissionService(gateway: const _Granted()),
    ),
  ));
  await _settle(tester);
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await _settle(tester);
  }
  repo.calls.clear();
  return repo;
}

int _typingCalls(FakeRepository repo) =>
    repo.calls.where((String c) => c.startsWith('sendTypingSignal')).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DateTime now = DateTime(2026, 1, 1, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    now = DateTime(2026, 1, 1, 12);
    // ساعة واحدة للتطبيق كله، ومصدرها القابل للاستبدال هو ده.
    WallClock.wallSource = () => now;
    // المرجع لازم يتبني من نفس المصدر، وإلا `WallClock` بيعتبر ساعة
    // التست «قفزة» ويرجّع وقته الحقيقي.
    WallClock.resetForTest();
  });

  tearDown(() {
    WallClock.wallSource = DateTime.now;
  });

  testWidgets('أول حرف بيبعت إشارة واحدة', (WidgetTester tester) async {
    final FakeRepository repo = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'م');
    await tester.pump(const Duration(milliseconds: 50));

    expect(_typingCalls(repo), 1);
  });

  testWidgets('حرف تاني في أقل من ٣ ثواني ما بيبعتش', (WidgetTester tester) async {
    final FakeRepository repo = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'م');
    await tester.pump(const Duration(milliseconds: 50));

    now = now.add(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).first, 'مس');
    await tester.pump(const Duration(milliseconds: 50));

    expect(_typingCalls(repo), 1, reason: 'الـthrottle ٣ ثواني');
  });

  testWidgets('لما المهلة تعدّي، الإشارة بتتبعت تاني', (WidgetTester tester) async {
    final FakeRepository repo = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'م');
    await tester.pump(const Duration(milliseconds: 50));

    // ٤ ثواني: جوّه تسامح `WallClock` (دقيقتين) فبيرجّع الوقت الجديد،
    // وبره مهلة الـ٣ ثواني الحقيقية.
    now = now.add(const Duration(seconds: 4));
    await tester.enterText(find.byType(TextField).first, 'مس');
    await tester.pump(const Duration(milliseconds: 50));

    expect(_typingCalls(repo), 2, reason: 'المهلة عدّت، إشارة جديدة');
  });

  testWidgets('محادثة مقفولة للكتابة: مفيش إشارة', (WidgetTester tester) async {
    final FakeRepository repo = await _open(tester, readOnly: true);

    // الكومبوزر نفسه بيتقفل: مفيش خانة كتابة أصلًا، فمفيش إشارة.
    expect(find.byType(TextField), findsNothing);
    expect(_typingCalls(repo), 0);
  });

  test('إعداد البث مفتوح افتراضيًا', () {
    // البوابة اللي في العميل: مفتاح التشغيل + إعداد المستخدم. الافتراضي
    // لازم يبقى مفتوح، وإلا الإشارة مش بتتبعت أبدًا من غير ما المستخدم
    // يعرف.
    expect(AppSettingsStore.defaultTypingBroadcast, isTrue);
    expect(AppSettingsStore.instance.typingBroadcast.value, isTrue);
    expect(SupabaseChatRepository.typingBroadcastAllowed(), isTrue);
  });

  test('send() بيشتغل قبل ما watch تتنادى (chatId من النداء)', () async {
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    final TypingService typing =
        TypingService(repository: repo, myUserId: repo.me.id);

    await typing.send(chatId: 'chat-1');

    expect(_typingCalls(repo), 1,
        reason: 'الإشارة مش متسوبة على اشتراك القناة');
    await typing.dispose();
  });

  test('البوابة: إعداد البث المقفول بيمنع الإشارة', () {
    // `debugPrint` مش بيتشال في release، فالسبب بيتسجل في `PerfLog` مش في
    // الكونسول. البوابة نفسها هي اللي بنتأكد منها هنا؛ السجل بيتكتب جوه
    // `sendTypingSignal` بعد نفس الشرط بالحرف.
    final bool before = AppSettingsStore.instance.typingBroadcast.value;
    AppSettingsStore.instance.typingBroadcast.value = false;
    addTearDown(() => AppSettingsStore.instance.typingBroadcast.value = before);

    expect(SupabaseChatRepository.typingBroadcastAllowed(), isFalse);
  });
}

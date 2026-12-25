import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/notifications_troubleshoot_screen.dart';
import 'package:messenger/features/settings/settings_kit.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حوار النظام «السماح بتشغيل التطبيقات دائمًا في الخلفية؟»
/// (`ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`) ما ينفعش يطلع من غير
/// ما المستخدم يطلبه بنفسه.
///
/// القرار: الإشعارات بتشتغل بـFCM عالي الأولوية، فالتطبيق مش محتاج «تشغيل
/// دائم في الخلفية». الخيار فاضل في شاشة إصلاح الإشعارات بس، لمن يدوّر
/// عليه بنفسه.
///
/// الاختبار بيحرس:
/// ١) قايمة المحادثات ما بتطلبش الإعفاء أبدًا — لا في أول فتح، ولا بعد
///    فتح محادثة، ولا بعد أي لمس.
/// ٢) شاشة الإصلاح لسه بتطلبه لما المستخدم يدوس البند.
ChatSummary chatRow(int i) => ChatSummary(
      id: 'c$i',
      type: ChatType.group,
      title: 'فريق $i',
      myRole: ChatRole.owner,
      seq: i,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
      lastMessageText: 'آخر رسالة $i',
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
    );

/// بوابة أذونات في الذاكرة: بتسجّل كل طلب إعفاء بطارية.
class _RecordingGateway implements PermissionGateway {
  final List<String> requested = <String>[];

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
  Future<bool> openAutostartSettings() async => true;

  @override
  Future<DeviceVendor> deviceVendor() async => const DeviceVendor(
        manufacturer: 'Xiaomi',
        brand: 'Redmi',
        sdkInt: 34,
      );

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {
    requested.add('requestIgnoreBatteryOptimizations');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // قناة الأذونات: بنسجّلها عشان نتأكد إن القايمة ما بتطلبش إعفاء.
  const MethodChannel channel = MethodChannel('messenger/permissions');
  late List<String> calls;

  setUp(() {
    calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call.method);
      return switch (call.method) {
        'status' => 'granted',
        'deviceInfo' => <String, Object?>{
            'manufacturer': 'Xiaomi',
            'brand': 'Redmi',
            'sdk': 34,
          },
        _ => true,
      };
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<FakeRepository> pumpList(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[for (int i = 1; i <= 3; i++) chatRow(i)],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('قايمة المحادثات ما بتطلبش إعفاء البطارية ولا بتعرض شريطه',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpList(tester);

    // مفيش شريط ولا زرار «تمام» في القايمة.
    expect(find.text('خلّي رسايل تشتغل في الخلفية'), findsNothing);
    expect(find.text('تمام'), findsNothing);

    // فتح محادثة والرجوع — لسه مفيش أي طلب.
    await tester.tap(find.text('فريق 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    expect(find.text('خلّي رسايل تشتغل في الخلفية'), findsNothing);
    expect(
      calls.where((String m) => m == 'requestIgnoreBatteryOptimizations'),
      isEmpty,
      reason: 'قايمة المحادثات فتحت حوار إعفاء البطارية من غير طلب المستخدم',
    );
  });

  testWidgets('شاشة إصلاح الإشعارات لسه بتطلب الإعفاء بالدوس', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _RecordingGateway gateway = _RecordingGateway();
    await tester.pumpWidget(MaterialApp(
      home: NotificationsTroubleshootScreen(
        service: PermissionService(gateway: gateway),
      ),
    ));
    await tester.pumpAndSettle();

    expect(gateway.requested, isEmpty, reason: 'الشاشة طلبت الإعفاء من غير دوسة');

    expect(find.textContaining('إعفاء البطارية'), findsWidgets);
    // أول بند في الكارت هو «إعفاء البطارية».
    final Finder tile = find.byType(SettingsKitTile).first;
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(
      gateway.requested,
      hasLength(1),
      reason: 'بند الإعفاء ما طلبش الإعفاء لما المستخدم داس عليه',
    );
  });
}

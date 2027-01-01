import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/notification_open_link.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/calls/call_kit_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حاجات المنصة اللي الإشعارات بتقف عليها:
///   ١) قنوات أندرويد ٨+ — هي اللي بتحدد الصوت والاهتزاز والأهمية،
///      وإعداداتها مبتتغيّرش بعد الإنشاء، فلو ناقصة أو غلط مفيش رجعة.
///   ٢) إذن الإشعارات (أندرويد ١٣+) — بيتطلب باسم `notifications` من القناة
///      اللي MainActivity بيسمعها.
///   ٣) لينك فتح الإشعار على الويب (`?chat=<id>`).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel notifications =
      MethodChannel('dexterous.com/flutter/local_notifications');
  const MethodChannel permissions = MethodChannel('messenger/permissions');

  // قنوات بلجن CallKit. في بيئة الاختبار مفيش بلجن مسجّل، و`acceptCallHandle`
  // بتبعت `setAcceptCallHandle` من غير ما حد يستنى الـFuture بتاعها، فالفشل
  // (MissingPluginException) بيطلع كخطأ غير متزامن في الـzone بتاع الاختبار —
  // بيظهر أو مايظهرش حسب التوقيت. ده اللي كان بيخلّي الـCI يحمر مرة ومرة
  // يعدّي على نفس الكوميت.
  const MethodChannel callkit = MethodChannel('flutter_callkit_incoming');
  const MethodChannel callkitEvents =
      MethodChannel('flutter_callkit_incoming_events');

  final List<MethodCall> calls = <MethodCall>[];
  final List<MethodCall> callkitCalls = <MethodCall>[];

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getActiveNotifications':
          return <Object>[];
        default:
          return null;
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (MethodCall call) async {
      calls.add(call);
      return 'granted';
    });
    // CallKit: القناة العادية بترجّع null (نداء ناجح من غير بلجن)، وقناة
    // الأحداث بتتعامل مع listen/cancel زي بلجن صامت.
    callkitCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callkit, (MethodCall call) async {
      callkitCalls.add(call);
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callkitEvents, (MethodCall call) async {
      callkitCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callkit, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(callkitEvents, null);
  });

  test('القنوات الأربعة بتتعمل بأهمية عالية وتركيبات الصوت والاهتزاز', () async {
    await NotificationService.instance.init();

    final channels = calls
        .where((call) => call.method == 'createNotificationChannel')
        .map((call) => (call.arguments as Map).cast<Object?, Object?>())
        .toList();

    expect(channels, hasLength(4), reason: 'صوت+اهتزاز، صوت، اهتزاز، صامت');
    final ids = channels.map((c) => '${c['id']}').toSet();
    expect(ids, containsAll(<String>[
      'messages_channel_v2',
      'messages_channel_v2_10',
      'messages_channel_v2_01',
      'messages_channel_v2_00',
    ]));
    for (final channel in channels) {
      expect(channel['importance'], 4, reason: 'IMPORTANCE_HIGH = 4');
    }
    // الصامت مفيش فيه صوت ولا اهتزاز، واللي فيه صوت+اهتزاز الاتنين.
    final silent = channels.firstWhere(
      (c) => '${c['id']}' == 'messages_channel_v2_00',
    );
    expect(silent['playSound'], isFalse);
    expect(silent['enableVibration'], isFalse);
    final loud = channels.firstWhere(
      (c) => '${c['id']}' == 'messages_channel_v2',
    );
    expect(loud['playSound'], isTrue);
    expect(loud['enableVibration'], isTrue);
  });

  test('إذن الإشعارات بيتطلب باسم notifications على قناة المنصة', () async {
    final state = await PermissionService.instance.status(
      AppPermission.notifications,
    );

    expect(state, PermissionState.granted);
    final call = calls.last;
    expect(call.method, 'status');
    expect((call.arguments as Map)['permission'], 'notifications');
  });

  test('لينك فتح الإشعار: بنقبل معرّف المحادثة بس', () {
    const id = '7b1f7c2e-8f0a-4b7c-9d3e-1a2b3c4d5e6f';
    expect(chatIdFromUri(Uri.parse('https://app.example/?chat=$id')), id);
    expect(chatIdFromUri(Uri.parse('https://app.example/')), isNull);
    expect(chatIdFromUri(Uri.parse('https://app.example/?chat=')), isNull);
    expect(
      chatIdFromUri(Uri.parse('https://app.example/?chat=<script>')),
      isNull,
      reason: 'أي قيمة مش معرّف محادثة مش بتفتح حاجة',
    );
  });

  test('المكالمات: الاشتراك في أحداث CallKit بيتعمل مرة واحدة ومش بيرمي', () async {
    // من غير الاشتراك ده، شاشة المكالمة الواردة بتظهر على القفل والدوس على
    // «قبول»/«رفض» مبيعملش حاجة. الاختبار بيتأكد إن النداء آمن ومتكرر —
    // الاشتراك نفسه بيتنادى من main.
    await CallKitService.instance.init();
    await CallKitService.instance.init();
    await CallKitService.instance.dispose();

    // النداءات اللي البلجن بيعملها من غير ما حد يستنى نتيجتها بتوصل بعد
    // آخر await: بنسيب الميكروتاسك يخلص جوه الاختبار عشان النتيجة تبقى
    // حتمية (من غير كده الخطأ كان بيظهر بعد ما الاختبار يخلص).
    await Future<void>.delayed(Duration.zero);

    // التسجيل بيحصل مرة واحدة بس، والاشتراك في الأحداث بيتعمل مرة واحدة.
    expect(
      callkitCalls.where((call) => call.method == 'setAcceptCallHandle').length,
      1,
      reason: 'init تاني ما بيسجّلش الـhandle تاني',
    );
    expect(
      callkitCalls.where((call) => call.method == 'listen').length,
      1,
      reason: 'اشتراك واحد في أحداث المكالمات',
    );
  });
}

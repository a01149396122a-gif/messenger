import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/native_notification_bridge.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الجسر الأصلي: النداء اللي بيروح لـKotlin لازم يبقى بالشكل اللي
/// `RasayelNotificationBridge` بيقراه بالحرف، والمسار في
/// `NotificationService._show` لازم يختار باك-إند واحد لكل عرض (راية)،
/// ومايرجعش للمكتبة غير لما الجسر يقول إنه ماعرضش حاجة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel bridgeChannel =
      MethodChannel(NativeNotificationBridge.channelName);
  const MethodChannel pluginChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');

  final List<MethodCall> bridgeCalls = <MethodCall>[];
  final List<MethodCall> pluginCalls = <MethodCall>[];

  /// رد `showMessageNotification`. الحالة هي اللي بتحدد هل المكتبة تعرض.
  Map<String, Object?> showReply = <String, Object?>{'status': 'posted'};

  /// راية الباك-إند اللي الجسر بيرجّعها.
  String backend = 'legacy';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    bridgeCalls.clear();
    pluginCalls.clear();
    showReply = <String, Object?>{'status': 'posted'};
    backend = 'legacy';
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, (MethodCall call) async {
      bridgeCalls.add(call);
      switch (call.method) {
        case 'getNotificationBackend':
          return backend;
        case 'showMessageNotification':
          return showReply;
        case 'claimNotification':
          return <String, Object?>{'status': 'acquired', 'claimToken': 't-1'};
        case 'recordMessageForSummary':
          return true;
        default:
          return true;
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, (MethodCall call) async {
      pluginCalls.add(call);
      return call.method == 'initialize' ? true : null;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginChannel, null);
  });

  List<MethodCall> pluginShows() => pluginCalls
      .where((MethodCall c) => c.method == 'show')
      .toList(growable: false);

  test('showMessage بيبعت كل الحقول اللي الكارت محتاجها', () async {
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    final DateTime at = DateTime.fromMillisecondsSinceEpoch(1700000000000);

    final bool ok = await bridge.showMessage(
      chatId: 'chat-1',
      messageId: 'msg-9',
      senderName: 'نور',
      chatTitle: 'نور',
      body: 'إزيك',
      isGroup: false,
      playSound: false,
      timestamp: at,
    );

    expect(ok, isTrue);
    final MethodCall call = bridgeCalls.single;
    expect(call.method, 'showMessageNotification');
    final Map<Object?, Object?> args = call.arguments as Map<Object?, Object?>;
    expect(args['chatId'], 'chat-1');
    expect(args['messageId'], 'msg-9');
    expect(args['senderName'], 'نور');
    expect(args['body'], 'إزيك');
    expect(args['isGroup'], isFalse);
    expect(args['playSound'], isFalse);
    expect(args['vibrate'], isTrue);
    expect(args['timestampMs'], at.millisecondsSinceEpoch);
  });

  test('نداء ناقص (بدون chatId أو messageId) مابيروحش للجسر', () async {
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    expect(
        await bridge.showMessage(
            chatId: '', messageId: 'm', senderName: 'ن', body: 'ب'),
        isFalse);
    expect(
        await bridge.showMessage(
            chatId: 'c', messageId: '', senderName: 'ن', body: 'ب'),
        isFalse);
    expect(bridgeCalls, isEmpty);
  });

  test('فشل الجسر بيرجع false (المستدعي يستخدم المسار البديل)', () async {
    showReply = <String, Object?>{'status': 'failed_no_display'};
    final NativeNotificationBridge bridge = NativeNotificationBridge();
    expect(
        await bridge.showMessage(
            chatId: 'c', messageId: 'm', senderName: 'ن', body: 'ب'),
        isFalse);
  });

  test('رد قديم (bool) بيتفسّر زي الحالة', () {
    expect(NativeNotificationBridge.normalizeStatus(true)['status'], 'posted');
    expect(
      NativeNotificationBridge.normalizeStatus(false)['status'],
      'failed_no_display',
    );
    expect(
      NativeNotificationBridge.normalizeStatus(null)['status'],
      'failed_ambiguous',
    );
  });

  test('الراية legacy: الجسر مابيعرضش، والمكتبة هي اللي بتعرض', () async {
    await NotificationService.instance.init();
    pluginCalls.clear();
    bridgeCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-1', title: 'نور', body: 'إزيك');

    expect(shown, isTrue);
    expect(
      bridgeCalls.map((MethodCall c) => c.method),
      isNot(contains('showMessageNotification')),
      reason: 'الراية legacy: مسار العرض الأصلي مش بيتنادى خالص',
    );
    expect(pluginShows(), hasLength(1));
  });

  test('الراية native: الجسر بيعرض، والمكتبة مش بتتعرض', () async {
    backend = 'native';
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-1', title: 'نور', body: 'إزيك');

    expect(shown, isTrue);
    expect(bridgeCalls.map((MethodCall c) => c.method),
        contains('showMessageNotification'));
    expect(pluginShows(), isEmpty,
        reason: 'لو الجسر عرض، مفيش إشعار تاني من المكتبة');
  });

  test('الراية native + failed_no_display: المكتبة بتعرض مرة واحدة', () async {
    backend = 'native';
    showReply = <String, Object?>{'status': 'failed_no_display'};
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-2', title: 'نور', body: 'إزيك');

    expect(shown, isTrue);
    expect(pluginShows(), hasLength(1), reason: 'البديل لازم يعرض فعلاً');
  });

  test('الراية native + failed_ambiguous: مفيش رجوع للمكتبة (مفيش تكرار)',
      () async {
    backend = 'native';
    showReply = <String, Object?>{'status': 'failed_ambiguous'};
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-2', title: 'نور', body: 'إزيك');

    expect(shown, isTrue, reason: 'Retain the claim after an uncertain post');
    expect(pluginShows(), isEmpty,
        reason: 'الجسر ممكن يكون عرض: الرجوع هنا بيعمل إشعارين');
  });

  test('الراية native + suppressed_duplicate: مفيش عرض تاني', () async {
    backend = 'native';
    showReply = <String, Object?>{'status': 'suppressed_duplicate'};
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-2', title: 'نور', body: 'إزيك');

    expect(shown, isTrue, reason: 'الإشعار موجود أصلًا — مش فشل');
    expect(pluginShows(), isEmpty);
  });

  test('لما المكتبة تعرض، الملخّص بيتحدّث من نفس عدّاد الجسر', () async {
    // الجسر مش بيعرض الكارت (الراية legacy)، فالمكتبة بتعرضه. بس الملخّص
    // بتاع الجسر بيعدّ من سجله، فلازم نسجّل الرسالة عنده — وإلا كان عندنا
    // عدّادين.
    await NotificationService.instance.init();
    pluginCalls.clear();
    bridgeCalls.clear();

    await NotificationService.instance
        .debugShow(chatId: 'c-3', title: 'نور', body: 'إزيك');

    expect(bridgeCalls.map((MethodCall c) => c.method),
        contains('recordMessageForSummary'),
        reason: 'الملخّص لازم يعرف بالرسالة اللي المكتبة عرضتها');
    expect(pluginShows(), hasLength(1),
        reason: 'إشعار واحد بس من المكتبة — مفيش ملخّص تاني من الدارت');
  });

  test('القناة مش مسجّلة في المحرك ده: المكتبة بتعرض (مفيش إشعار بيضيع)', () async {
    // بيحصل لما البلجن ميتسجلش في محرك الإشعارات في الخلفية: النداء بيرمي
    // MissingPluginException قبل ما يوصل لـKotlin. يعني مفيش `notify`،
    // فالرجوع للمكتبة آمن — وأي إشعار بيضيع هنا معناه رسالة المستخدم مشافش.
    //
    // الحالة الأولى: الجسر نفسه بيلوّنها `failed_no_display` مش ambiguous.
    final NativeNotificationBridge orphan = NativeNotificationBridge(
      channel: const MethodChannel('rasayel/not_registered_here'),
    );
    final Map<String, Object?> res = await orphan.showMessageWithStatus(
      chatId: 'c-missing',
      messageId: 'm-missing',
      senderName: 'نور',
      body: 'إزيك',
    );
    expect(res['status'], 'failed_no_display', reason: res['reason']?.toString());

    // الحالة التانية: الخدمة كلها. القناة مش موجودة خالص، فالراية بتتقري
    // legacy، والإشعار لسه بيطلع من المكتبة.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, null);
    await NotificationService.instance.init();
    pluginCalls.clear();

    final bool shown = await NotificationService.instance
        .debugShow(chatId: 'c-missing-2', title: 'نور', body: 'إزيك');

    expect(shown, isTrue);
    expect(pluginShows(), hasLength(1),
        reason: 'الجسر مالوش وجود هنا: المكتبة لازم تعرض بدله');
  });

  test('native queue wake is a hint, not an action payload', () async {
    final bridge = NativeNotificationBridge();
    var hints = 0;
    bridge.listen(() => hints++);
    addTearDown(bridge.stopListening);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage(
      bridgeChannel.name,
      bridgeChannel.codec.encodeMethodCall(const MethodCall('onNativePendingAction', {
        'actionId': 'old', 'type': 'reply', 'chatId': 'chat', 'text': 'ignore',
      })),
      (_) {},
    );
    expect(hints, 0);
    await messenger.handlePlatformMessage(
      bridgeChannel.name,
      bridgeChannel.codec.encodeMethodCall(const MethodCall('onPendingActionsAvailable')),
      (_) {},
    );
    expect(hints, 1);
    expect(bridgeCalls, isEmpty, reason: 'The consumer decides when it is ready to peek');
  });


  group('صورة المرسل على كارت الإشعار (NOTIF-AVATAR-001)', () {
    test('مرسل مش معروف: بترجع null من غير ما ترمي', () async {
      // المسار الحقيقي محتاج متجر الأفاتار والشبكة؛ اللي بنقيسه هنا إن
      // الفشل **بهدوء**: صورة ناقصة مش سبب يفشل الإشعار.
      SharedPreferences.setMockInitialValues(<String, Object>{});
      expect(await NotificationService.senderAvatarBytes(null), isNull);
      expect(await NotificationService.senderAvatarBytes(''), isNull);
      expect(await NotificationService.senderAvatarBytes('no-such-user'), isNull);
    });
  });
}

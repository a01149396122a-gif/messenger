import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/notification_counts.dart';
import 'package:messenger/data/app_route_observer.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/notifications/notification_identity.dart';
import 'package:messenger/data/push_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إشعارات الرسايل: إشعار واحد لكل محادثة، بيتشال أول ما المحادثة تتقرا،
/// والملخّص والأرقام بتتحسب من اللي فعلاً في الدرج — مش من عدّاد في الذاكرة
/// بيكبر ومابينقصش ولا بيتصفّر.
///
/// الدرج هنا وهمي: بنقلّد أندرويد (show / cancel / cancelAll /
/// getActiveNotifications) على نفس قناة البلجن، فالاختبار بيمشي على نفس
/// الكود الحقيقي مش على نسخة منه.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel('dexterous.com/flutter/local_notifications');

  /// الدرج: مفتاحه (tag#id) زي ما أندرويد بيميّز الإشعارات.
  final Map<String, Map<String, Object?>> tray =
      <String, Map<String, Object?>>{};

  String keyOf(Object? id, Object? tag) => '${tag ?? ''}#$id';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tray.clear();
    // البلجن في الاختبار مش مسجّل تلقائيًا زي التطبيق الحقيقي.
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      final Object? args = call.arguments;
      switch (call.method) {
        // البلجن بيعتبر التسجيل فاشل لو مارجعش true
        case 'initialize':
          return true;
        case 'show':
          final Map<Object?, Object?> map = (args as Map).cast<Object?, Object?>();
          final Map<Object?, Object?> specifics =
              (map['platformSpecifics'] as Map?)?.cast<Object?, Object?>() ??
                  <Object?, Object?>{};
          final String tag = '${specifics['tag'] ?? ''}';
          tray[keyOf(map['id'], tag)] = <String, Object?>{
            'id': map['id'],
            'tag': tag,
            'title': map['title'],
            'body': map['body'],
            'number': specifics['number'],
            'channelId': specifics['channelId'],
            'playSound': specifics['playSound'],
            'enableVibration': specifics['enableVibration'],
            'onlyAlertOnce': specifics['onlyAlertOnce'],
          };
          return null;
        case 'cancel':
          final Map<Object?, Object?> map = (args as Map).cast<Object?, Object?>();
          tray.remove(keyOf(map['id'], map['tag']));
          return null;
        case 'cancelAll':
          tray.clear();
          return null;
        case 'getActiveNotifications':
          return tray.values.toList();
        default:
          return null;
      }
    });
    await NotificationCounts.instance.clear();
    await NotificationService.instance.init();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  Map<String, Object?>? chatEntry(String chatId) => tray['chat_$chatId#0'];
  Map<String, Object?>? summaryEntry() => tray['msg_summary#1'];

  test('الإشعار بيتشال أول ما المحادثة تتقرا', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    expect(chatEntry('c1'), isNotNull, reason: 'الإشعار لازم يكون في الدرج');

    await NotificationService.instance.clearForChat('c1');

    expect(chatEntry('c1'), isNull, reason: 'المحادثة اتقرأت — الإشعار يختفي');
    expect(await NotificationCounts.instance.valueFor('c1'), 0);
  });

  test('فتح المحادثة على الشاشة بيشيل إشعارها', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    NotificationService.instance.setActiveChat('c1');
    // المسح مش مستني الدوسة — بنسيب الـ microtask تخلص
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(chatEntry('c1'), isNull);
    NotificationService.instance.setActiveChat(null);
  });

  test('الرقم على الإشعار بيبدأ من واحد وبيزيد مع كل رسالة', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    expect(chatEntry('c1')!['number'], 1);

    await NotificationService.instance.debugShow(chatId: 'c1');
    expect(chatEntry('c1')!['number'], 2,
        reason: 'إشعار واحد لكل محادثة، والرقم بيزيد');
    expect(tray.length, 1, reason: 'مفيش إشعارين لنفس المحادثة');
  });

  test('الرقم بيفضل صح بعد ما التطبيق يتقفل ويتفتح', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    await NotificationService.instance.debugShow(chatId: 'c1');
    // عملية جديدة: الذاكرة فاضية، التخزين هو اللي فاضل
    expect(await NotificationCounts.instance.valueFor('c1'), 2);
    await NotificationService.instance.debugShow(chatId: 'c1');
    expect(chatEntry('c1')!['number'], 3);
  });

  test('الملخّص بيظهر مع محادثتين وبيتشال لما تفضل واحدة', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    expect(summaryEntry(), isNull, reason: 'محادثة واحدة مش محتاجة ملخّص');

    await NotificationService.instance.debugShow(chatId: 'c2');
    expect(summaryEntry(), isNotNull);
    expect('${summaryEntry()!['body']}', contains('محادثتين'));

    await NotificationService.instance.clearForChat('c1');
    expect(summaryEntry(), isNull,
        reason: 'ملخّص بأرقام قديمة كان بيفضل في الدرج للأبد');
  });

  test('الإشعار اللي المستخدم مسحه بالإيد بيطلع من الحساب', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    await NotificationService.instance.debugShow(chatId: 'c2');
    tray.remove('chat_c2#0'); // المستخدم مسح إشعار c2 من الدرج

    await NotificationService.instance.clearForChat('c1');

    expect(await NotificationCounts.instance.valueFor('c2'), 0);
    expect(summaryEntry(), isNull);
  });

  test('الخروج من الحساب بيشيل كل الإشعارات', () async {
    await NotificationService.instance.debugShow(chatId: 'c1');
    await NotificationService.instance.debugShow(chatId: 'c2');
    expect(tray, isNotEmpty);

    await NotificationService.instance.stop();

    expect(tray, isEmpty, reason: 'إشعارات حساب خرج مش تفضل لحد الحساب اللي بعده');
    expect(await NotificationCounts.instance.valueFor('c1'), 0);
  });

  test('عنوان الإشعار: اسم الجروب مع المرسل، والفردية باسم المرسل', () {
    expect(
      NotificationService.notificationTitle(
        senderName: 'أحمد',
        chatTitle: 'العيلة',
        isGroup: true,
      ),
      'العيلة · أحمد',
    );
    expect(
      NotificationService.notificationTitle(
        senderName: 'أحمد',
        chatTitle: 'سارة',
        isGroup: false,
      ),
      'أحمد',
    );
    expect(
      NotificationService.notificationTitle(chatTitle: 'العيلة', isGroup: true),
      'العيلة',
      reason: 'مفيش اسم مرسل: اسم الجروب لوحده أنفع من «رسالة جديدة»',
    );
    expect(
      NotificationService.notificationTitle(),
      notificationFallbackTitle,
      reason: 'مفيش أي اسم: «رسالة جديدة» مش اسم التطبيق — الإشعار لازم '
          'يقول مين كلّم، ولما مفيش، مايقولش Kokly',
    );
  });

  test('الوسائط بتقول نوعها مش «رسالة جديدة»', () {
    expect(NotificationService.messagePreview(content: '', type: 'image'), 'صورة');
    expect(NotificationService.messagePreview(content: '   ', type: 'video'), 'فيديو');
    expect(NotificationService.messagePreview(content: '', type: 'voice'), 'رسالة صوتية');
    expect(NotificationService.messagePreview(content: '', type: 'sticker'), 'ملصق');
    expect(NotificationService.messagePreview(content: '', type: 'file'), 'ملف');
    expect(
      NotificationService.messagePreview(content: '', type: 'text'),
      'رسالة جديدة',
      reason: 'نص فاضي من غير نوع معروف: مفيش حاجة نقولها غير «رسالة جديدة»',
    );
    expect(
      NotificationService.messagePreview(content: '  أهلا   بيك ', type: 'image'),
      'أهلا بيك',
      reason: 'لو فيه نص (تعليق على صورة) النص هو اللي بيبان',
    );
  });

  test('شاشة القفل: النسخة العامة بتتبعت حتى والمعاينة مقفولة', () async {
    // الإعداد الافتراضي (المعاينة مقفولة) كان بيمنع النسخة العامة،
    // وشاشة القفل كانت بتعرض «محتويات مخفية» — يعني ولا اسم المرسل.
    final List<MethodCall> publicCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('messenger/notification_privacy'),
      (MethodCall call) async {
        publicCalls.add(call);
        return true;
      },
    );
    AppSettings.instance.notificationPreview.value = false;

    await NotificationService.instance.debugShow(
      chatId: 'c1',
      title: 'سارة',
      body: 'نص الرسالة',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(publicCalls, isNotEmpty);
    expect(publicCalls.last.arguments['title'], 'سارة');
    expect(publicCalls.last.arguments['body'], 'رسالة جديدة');
    expect(publicCalls.last.arguments['tag'], 'chat_c1');
  });

  test('نص الملخّص بالعربي الصح', () {
    expect(
      NotificationService.summaryText(chats: 2, messages: 2),
      'محادثتين · رسالتين جديدتين',
    );
    expect(
      NotificationService.summaryText(chats: 3, messages: 5),
      '٣ محادثات · ٥ رسايل جديدة',
    );
    expect(
      NotificationService.summaryText(chats: 11, messages: 11),
      '١١ محادثة · ١١ رسالة جديدة',
    );
    expect(
      NotificationService.summaryText(chats: 2, messages: 1),
      'محادثتين · رسالة جديدة',
    );
  });

  testWidgets('شات فوق شات: الرجوع بيرجّع المحادثة نشطة', (tester) async {
    final chat = directChat();
    final repo = FakeRepository(chats: <dynamic>[chat].cast());
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: <NavigatorObserver>[appRouteObserver],
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    // إشعار بيفتح المحادثة
    PushService.instance.openChat(chat.id);
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(NotificationService.instance.activeChatId, chat.id);

    // شاشة تانية فوقها: المحادثة بقت مش قدام المستخدم
    final context = tester.element(find.byType(ChatScreen));
    unawaited(Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    ));
    await tester.pumpAndSettle();
    expect(NotificationService.instance.activeChatId, isNull,
        reason: 'المستخدم مش شايف المحادثة، فالإشعار لازم يبان');

    // رجوع: المحادثة بقت قدامه تاني
    Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
    await tester.pumpAndSettle();
    expect(NotificationService.instance.activeChatId, chat.id,
        reason: 'من غير ده إشعارات بتوصل عن شات مفتوح قدام المستخدم');
    // اختبار widget بيراجع إن متغيرات التصحيح رجعت زي ما كانت
    debugDefaultTargetPlatformOverride = null;
  });

  test('الإشعار الصامت بيمشي على شانل صامت (بدون صوت ولا اهتزاز)', () async {
    await NotificationService.instance.debugShow(
      chatId: 'c1',
      silent: true,
    );
    final entry = chatEntry('c1')!;
    expect(entry['channelId'], 'messages_channel_v2_00',
        reason: 'القناة هي اللي بتحدد الصوت والاهتزاز في أندرويد ٨+');
    expect(entry['playSound'], isFalse);
    expect(entry['enableVibration'], isFalse);
    expect(entry['onlyAlertOnce'], isTrue,
        reason: 'التحديث الصامت مايعملش رنّة تانية');
  });

  test('سقف الرنّات في الدقيقة: نفس رقم السيرفر', () {
    final now = DateTime(2026, 12, 21, 15, 0);
    expect(NotificationService.alertCapPerChatPerMinute, 3);
    expect(
      NotificationService.overAlertCap(
        <DateTime>[now.subtract(const Duration(seconds: 10))],
        now,
      ),
      isFalse,
    );
    expect(
      NotificationService.overAlertCap(
        <DateTime>[
          now.subtract(const Duration(seconds: 5)),
          now.subtract(const Duration(seconds: 15)),
          now.subtract(const Duration(seconds: 25)),
        ],
        now,
      ),
      isTrue,
      reason: 'تلات رنّات في الدقيقة = الباقي صامت',
    );
    expect(
      NotificationService.overAlertCap(
        <DateTime>[
          now.subtract(const Duration(seconds: 61)),
          now.subtract(const Duration(seconds: 62)),
          now.subtract(const Duration(seconds: 63)),
        ],
        now,
      ),
      isFalse,
      reason: 'الرنّات القديمة خرجت من الدقيقة، فالعدّاد رجع',
    );
  });
}

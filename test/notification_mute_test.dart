import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/data/notification_counts.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/profile_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الكتم في مسار الإشعارات: المحادثة المكتومة مالهاش إشعار، والمنشن بس
/// هو اللي بيعدّيها — في المسارات التلاتة (ريل تايم، FCM والتطبيق مفتوح،
/// ومعالج الخلفية).
///
/// الدرج هنا وهمي زي `notification_clear_test`: بنقلّد أندرويد على نفس قناة
/// البلجن، فالاختبار بيمشي على نفس الكود الحقيقي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel('dexterous.com/flutter/local_notifications');

  final Map<String, Map<String, Object?>> tray =
      <String, Map<String, Object?>>{};

  String keyOf(Object? id, Object? tag) => '${tag ?? ''}#$id';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // مخزن نضيف لكل تست: الكاش اللي في الذاكرة مش بيتصفّر مع
    // setMockInitialValues في كل النسخ، واللي في تست مش المفروض يبان في اللي بعده.
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tray.clear();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      final Object? args = call.arguments;
      switch (call.method) {
        case 'initialize':
          return true;
        case 'show':
          final Map<Object?, Object?> map =
              (args as Map).cast<Object?, Object?>();
          final Map<Object?, Object?> specifics =
              (map['platformSpecifics'] as Map?)?.cast<Object?, Object?>() ??
                  <Object?, Object?>{};
          final String tag = '${specifics['tag'] ?? ''}';
          tray[keyOf(map['id'], tag)] = <String, Object?>{
            'id': map['id'],
            'tag': tag,
            'title': map['title'],
            'body': map['body'],
          };
          return null;
        case 'cancel':
          final Map<Object?, Object?> map =
              (args as Map).cast<Object?, Object?>();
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
    NotificationService.instance.setActiveChat(null);
    // الـisolate «جديد»: الذاكرة فاضية والتخزين هو المصدر، زي معالج FCM.
    NotificationService.instance.debugResetIsolateState();
    await AppLockService.instance.load();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  bool shownFor(String chatId) => tray.containsKey('chat_$chatId#0');

  Future<void> persistMuted(Set<String> ids) async {
    NotificationService.instance.setMutedChats(ids);
    // الكتابة على التخزين مش مستنية (unawaited) — بنسيبها تخلص.
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// المستخدم واسمه محفوظين على الجهاز زي ما التطبيق بيعملهم عند الدخول.
  Future<void> signedIn({String username = 'abdullah'}) async {
    await ProfileCache.instance.save(
      AppUser(id: 'u1', username: username, displayName: 'عبدالله'),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('notif_uid_v1', 'u1');
  }

  group('المنشن بيعدّي الكتم', () {
    test('محادثة مكتومة + رسالة عادية = مفيش إشعار', () async {
      await signedIn();
      await persistMuted(<String>{'c1'});
      NotificationService.instance.debugResetIsolateState();

      await NotificationService.instance.showFromPush(<String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c1',
        'seq': '7',
        'message_id': 'm-muted',
        'sender_name': 'سارة',
        'body': 'كلام عادي',
      });

      expect(shownFor('c1'), isFalse,
          reason: 'المحادثة مكتومة — مفيش إشعار ليها');
    });

    test('محادثة مكتومة + منشن ليّا = الإشعار بيوصل', () async {
      await signedIn();
      await persistMuted(<String>{'c1'});
      NotificationService.instance.debugResetIsolateState();

      await NotificationService.instance.showFromPush(<String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c1',
        'seq': '8',
        'message_id': 'm-mention',
        'sender_name': 'سارة',
        'body': 'يا @abdullah شوف ده',
      });

      expect(shownFor('c1'), isTrue,
          reason: 'السيرفر بيبعت للمذكور حتى لو كاتم (patch_111)');
    });

    test('محادثة مش مكتومة = الإشعار بيوصل عادي', () async {
      await signedIn();
      NotificationService.instance.debugResetIsolateState();

      await NotificationService.instance.showFromPush(<String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c2',
        'seq': '9',
        'message_id': 'm-open',
        'sender_name': 'سارة',
        'body': 'كلام عادي',
      });

      expect(shownFor('c2'), isTrue);
    });

    test('المستخدم مش معروف في الخلفية: بنسمح بدل ما نبلع الإشعار', () async {
      // البروفايل مش متخزّن (تنصيب قديم مثلًا): النص فيه منشن، بس مفيش
      // طريقة نتأكد إنه ليّا — فإشعار زيادة أهون من إشعار ضايع.
      await persistMuted(<String>{'c3'});
      NotificationService.instance.debugResetIsolateState();

      await NotificationService.instance.showFromPush(<String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c3',
        'seq': '10',
        'message_id': 'm-unknown',
        'sender_name': 'سارة',
        'body': 'يا @someone شوف ده',
      });

      expect(shownFor('c3'), isTrue);
    });

    test('محادثة مكتومة + منشن لحد تاني = مفيش إشعار', () async {
      await signedIn();
      await persistMuted(<String>{'c6'});
      NotificationService.instance.debugResetIsolateState();

      await NotificationService.instance.showFromPush(<String, dynamic>{
        'type': 'new_message',
        'chat_id': 'c6',
        'seq': '13',
        'message_id': 'm-other-mention',
        'sender_name': 'سارة',
        'body': 'يا @someone شوف ده',
      });

      expect(shownFor('c6'), isFalse,
          reason: 'منشن لحد تاني مش سبب ينبّهني في محادثة مكتومة');
    });
  });

  group('نفس القاعدة في مسار FCM والتطبيق مفتوح', () {
    test('مكتومة من غير منشن: مفيش إشعار', () async {
      await signedIn();
      NotificationService.instance.debugSetUser('u1');
      NotificationService.instance.setMutedChats(<String>{'c4'});

      await NotificationService.instance.onPushWhileAlive(
        chatId: 'c4',
        messageId: 'm-fg-1',
        seq: 11,
        senderName: 'سارة',
        body: 'كلام عادي',
      );

      expect(shownFor('c4'), isFalse);
    });

    test('مكتومة وفيها منشن: الإشعار بيوصل', () async {
      await signedIn();
      NotificationService.instance.debugSetUser('u1');
      NotificationService.instance.setMutedChats(<String>{'c5'});

      await NotificationService.instance.onPushWhileAlive(
        chatId: 'c5',
        messageId: 'm-fg-2',
        seq: 12,
        senderName: 'سارة',
        body: '@abdullah تعالى بسرعة',
      );

      expect(shownFor('c5'), isTrue,
          reason: 'المسار ده كان بيسكت المنشن لوحده');
    });
  });
}

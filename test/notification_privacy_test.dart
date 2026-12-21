import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:notification_privacy/notification_privacy.dart';

/// شاشة قفل الموبايل: اسم المرسل بس، والنص لما الجهاز يتفتح.
///
/// الإشعار اللي جسمه فيه نص حقيقي بياخد «نسخة عامة» من غير النص، والنظام
/// بيعرضها على شاشة القفل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel = MethodChannel('messenger/notification_privacy');

  group('قرار النسخة العامة', () {
    test('معاينة مفعّلة والجهاز مفتوح: الجسم فيه نص، فلازم نسخة عامة', () {
      expect(
        NotificationService.needsPublicVersion(
          previewEnabled: true,
          locked: false,
        ),
        isTrue,
      );
    });

    test('معاينة مقفولة: مفيش نص أصلًا، فمفيش نسخة عامة', () {
      expect(
        NotificationService.needsPublicVersion(
          previewEnabled: false,
          locked: false,
        ),
        isFalse,
      );
    });

    test('التطبيق مقفول: الجسم «رسالة جديدة» أصلًا', () {
      expect(
        NotificationService.needsPublicVersion(
          previewEnabled: true,
          locked: true,
        ),
        isFalse,
      );
    });

    test('الجسم الآمن ثابت ومفيهوش نص رسالة', () {
      expect(NotificationService.safeBody, 'رسالة جديدة');
    });
  });

  group('قناة النسخة العامة', () {
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('بتبعت الـtag والعنوان والجسم الآمن', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });

      final ok = await NotificationPrivacy.addPublicVersion(
        tag: 'chat_chat-1',
        id: 0,
        title: 'سارة',
        body: NotificationService.safeBody,
      );

      expect(ok, isTrue);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'addPublicVersion');
      expect(calls.single.arguments['tag'], 'chat_chat-1');
      expect(calls.single.arguments['id'], 0);
      expect(calls.single.arguments['title'], 'سارة');
      expect(calls.single.arguments['body'], 'رسالة جديدة');
    });

    test('من غير قناة (ويب): بترجع false من غير ما ترمي', () async {
      final ok = await NotificationPrivacy.addPublicVersion(
        tag: 'chat_chat-1',
        id: 0,
        title: 'سارة',
        body: 'رسالة جديدة',
      );
      expect(ok, isFalse);
    });
  });
}

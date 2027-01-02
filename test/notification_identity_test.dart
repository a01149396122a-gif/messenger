// test-quality: منطق بحت — بناء نص العنوان من قيم مدخلة، مفيش فعل واجهة ولا
// شبكة ولا حالة بيت. التستات بتقيس دالة نصية بس.
import 'package:messenger/data/notifications/notification_identity.dart';
import 'package:flutter_test/flutter_test.dart';

/// قواعد عنوان الإشعار ومنع إشعار رسايل المستخدم نفسه.
///
/// دي شكاوى عبدالله ٣٠ ديسمبر، وكل تست هنا بيقفل واحدة منهم:
///  ١) «مش جايبه لي اصلا اسم المرسل زي وتساب» — العنوان لازم يبقى اسم واحد
///     بعت، ومش اسم التطبيق، ومش فاضي.
///  ٢) «إشعارات بتوصل لرسايلي أنا» — رسالة المستخدم نفسه مالهاش إشعار.
void main() {
  group('عنوان الإشعار', () {
    test('فردية: اسم المرسل لوحده', () {
      expect(
        buildNotificationTitle(senderName: 'أحمد', chatTitle: 'أحمد'),
        'أحمد',
      );
    });

    test('جروب: اسم الجروب قبل اسم المرسل', () {
      expect(
        buildNotificationTitle(
          senderName: 'أحمد',
          chatTitle: 'العيلة',
          isGroup: true,
        ),
        'العيلة · أحمد',
      );
    });

    test('جروب من غير عنوان: اسم المرسل', () {
      expect(
        buildNotificationTitle(senderName: 'أحمد', isGroup: true),
        'أحمد',
      );
    });

    test('مفيش اسم مرسل: اسم المحادثة', () {
      expect(
        buildNotificationTitle(chatTitle: 'العيلة', isGroup: true),
        'العيلة',
      );
      expect(buildNotificationTitle(chatTitle: 'سارة'), 'سارة');
    });

    test('مفيش أي حاجة: «رسالة جديدة» — مش اسم التطبيق ومش فاضي', () {
      final String title = buildNotificationTitle();
      expect(title, notificationFallbackTitle);
      expect(title.trim(), isNotEmpty);
      expect(title, isNot('Kokly'));
    });

    test('مسافات زيادة بتتشال، والمسافات لوحدها = فاضي', () {
      expect(buildNotificationTitle(senderName: '  أحمد  '), 'أحمد');
      expect(
        buildNotificationTitle(senderName: '   ', chatTitle: '  '),
        notificationFallbackTitle,
      );
      expect(
        buildNotificationTitle(senderName: ' أحمد ', chatTitle: ' العيلة ', isGroup: true),
        'العيلة · أحمد',
      );
    });
  });

  group('قراءة is_group من الحمولة', () {
    test('boolean من البث (jsonb)', () {
      expect(flagIsTrue(true), isTrue);
      expect(flagIsTrue(false), isFalse);
    });

    test('نص من FCM', () {
      expect(flagIsTrue('1'), isTrue);
      expect(flagIsTrue(' 1 '), isTrue);
      expect(flagIsTrue('true'), isTrue);
      expect(flagIsTrue('0'), isFalse);
      expect(flagIsTrue(''), isFalse);
    });

    test('رقم أو null', () {
      expect(flagIsTrue(1), isTrue);
      expect(flagIsTrue(0), isFalse);
      expect(flagIsTrue(null), isFalse);
    });
  });

  group('رسالة المستخدم نفسه', () {
    const String me = 'u-me';
    const String other = 'u-other';

    test('المرسل هو المستخدم الحالي: تتخطى', () {
      expect(isOwnMessage(senderId: me, currentUserId: me), isTrue);
      expect(shouldSkipSelfPush(senderId: me, currentUserId: me), isTrue);
    });

    test('مرسل تاني: متتخطاش', () {
      expect(isOwnMessage(senderId: other, currentUserId: me), isFalse);
      expect(shouldSkipSelfPush(senderId: other, currentUserId: me), isFalse);
    });

    test('مش عارفين مين المرسل: منسكّتش (إشعار زيادة أهون من إشعار ضايع)', () {
      expect(shouldSkipSelfPush(senderId: null, currentUserId: me), isFalse);
      expect(shouldSkipSelfPush(senderId: '', currentUserId: me), isFalse);
      expect(shouldSkipSelfPush(senderId: other, currentUserId: null), isFalse);
    });

    test('client_msg_id بتاع رسالة لسه في الطابور: تتخطى', () {
      expect(
        shouldSkipSelfPush(
          senderId: other,
          currentUserId: me,
          clientMsgId: 'cm-1',
          ownClientMsgIds: <String>{'cm-1', 'cm-2'},
        ),
        isTrue,
      );
    });

    test('client_msg_id مش بتاعي: متتخطاش', () {
      expect(
        shouldSkipSelfPush(
          senderId: other,
          currentUserId: me,
          clientMsgId: 'cm-9',
          ownClientMsgIds: <String>{'cm-1'},
        ),
        isFalse,
      );
    });
  });

  group('أول قيمة مش فاضية', () {
    test('بتاخد أول واحدة فيها نص', () {
      expect(firstNonEmpty(<String?>['', '  ', 'أحمد', 'سارة']), 'أحمد');
    });

    test('كلهم فاضيين: null', () {
      expect(firstNonEmpty(<String?>[null, '', '   ']), isNull);
      expect(firstNonEmpty(const <String?>[]), isNull);
    });
  });
}

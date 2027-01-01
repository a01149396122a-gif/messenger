import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_privacy_signal.dart';

/// إشارة تغيير خصوصية الحالة: عقد بسيط بين المُرسل والمستقبل.
void main() {
  test('الإشارة فيها معرّف المُرسل بس', () {
    expect(
      statusPrivacySignalPayload('u-1'),
      <String, dynamic>{'user_id': 'u-1'},
    );
    expect(statusPrivacySignalPayload('u-1').keys, <String>['user_id']);
  });

  test('اسم الحدث والموضوع ثابتين', () {
    expect(statusPrivacyChangedEvent, isNotEmpty);
    expect(statusPrivacySignalTopic, isNotEmpty);
    expect(statusPrivacyChangedEvent, isNot(statusPrivacySignalTopic));
  });
}

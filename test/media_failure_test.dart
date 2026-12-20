import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('413 / oversize = الملف أكبر من المسموح', () {
    expect(mediaFailureOf(const MediaTooLarge(1)), MediaFailure.tooLarge);
    expect(
      mediaFailureOf(const StorageException('oversize_deleted', statusCode: '413')),
      MediaFailure.tooLarge,
    );
    expect(
      mediaFailureMessage(const MediaTooLarge(1)),
      'الملف أكبر من المسموح (فيديو ٥٠ ميجا، صور وملفات ١٠ ميجا).',
    );
  });

  test('415 unsupported_type = النوع مش مدعوم', () {
    expect(
      mediaFailureOf(const StorageException('unsupported_type', statusCode: '415')),
      MediaFailure.unsupported,
    );
    expect(mediaFailureMessage(const UnsupportedMediaType('x.zip')),
        'النوع ده مش مدعوم.');
  });

  test('403 invite_required = الحساب مش مفعّل', () {
    const error = FunctionException(status: 403, details: <String, Object>{'error': 'invite_required'});
    expect(mediaFailureOf(error), MediaFailure.notActivated);
    expect(mediaFailureMessage(error), 'حسابك لسه مش مفعّل.');
  });

  test('404 not_found = الملف مش وصل للسيرفر', () {
    const error = FunctionException(status: 404, details: <String, Object>{'error': 'not_found'});
    expect(mediaFailureOf(error), MediaFailure.notArrived);
    expect(mediaFailureMessage(error), 'الملف مش وصل للسيرفر، جرّب تاني.');
  });

  test('أي فشل تاني = الرفع فشل', () {
    expect(mediaFailureOf(StateError('boom')), MediaFailure.other);
    expect(mediaFailureMessage(StateError('boom')), 'الرفع فشل، جرّب تاني.');
  });

  test('الفشل الدائم بس هو اللي مش بيدخل الطابور', () {
    expect(mediaFailureIsPermanent(const MediaTooLarge(1)), isTrue);
    expect(mediaFailureIsPermanent(const UnsupportedMediaType('x')), isTrue);
    expect(
      mediaFailureIsPermanent(
        const FunctionException(status: 403, details: <String, Object>{'error': 'invite_required'}),
      ),
      isTrue,
    );
    // 404 و«فشل عام» بيتعادوا (ممكن يكون النت).
    expect(
      mediaFailureIsPermanent(
        const FunctionException(status: 404, details: <String, Object>{'error': 'not_found'}),
      ),
      isFalse,
    );
    expect(mediaFailureIsPermanent(StateError('x')), isFalse);
  });
}

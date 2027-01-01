// v7: الفشل بقى بيقول سببه — صلاحية / شبكة / ملف تلف — بدل «تعذّر التحميل»
// لكل حاجة.

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_failure.dart';

void main() {
  group('تصنيف سبب الفشل', () {
    test('403 صلاحية، 404 مش موجود، شبكة، وملف تلف', () {
      expect(classifyMediaFailure('http_403'), MediaFailureKind.forbidden);
      expect(classifyMediaFailure('http_404'), MediaFailureKind.missing);
      expect(classifyMediaFailure('not_found'), MediaFailureKind.missing);
      expect(
        classifyMediaFailure('SocketException: Failed host lookup'),
        MediaFailureKind.network,
      );
      expect(classifyMediaFailure('corrupt_webp'), MediaFailureKind.corrupt);
      expect(classifyMediaFailure('short_read'), MediaFailureKind.corrupt);
      expect(classifyMediaFailure(null), MediaFailureKind.unknown);
      // مسار مش مدعوم من `media-read-url`: مش «شبكة»، ده مسار مش موجود.
      expect(classifyMediaFailure('read_url_400_bad_path'),
          MediaFailureKind.missing);
    });

    test('النصوص مختلفة، والزرار للشبكة بس', () {
      expect(mediaFailureLabel(MediaFailureKind.forbidden),
          isNot(mediaFailureLabel(MediaFailureKind.network)));
      expect(mediaFailureLabel(MediaFailureKind.corrupt),
          isNot(mediaFailureLabel(MediaFailureKind.network)));
      expect(mediaFailureRetryable(MediaFailureKind.network), isTrue);
      expect(mediaFailureRetryable(MediaFailureKind.forbidden), isFalse);
      expect(mediaFailureRetryable(MediaFailureKind.corrupt), isFalse);
    });
  });

}

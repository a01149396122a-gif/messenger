import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';

void main() {
  test('نفس المسار بيدي نفس المفتاح دايماً', () {
    const path = 'chat-1/user-2/msg-3.webp';
    expect(MediaCache.keyFor(path), MediaCache.keyFor(path));
  });

  test('مسارات مختلفة مفاتيحها مختلفة', () {
    expect(
      MediaCache.keyFor('chat-1/u/m1.webp'),
      isNot(MediaCache.keyFor('chat-1/u/m2.webp')),
    );
  });

  test('المفتاح مفيهوش المسار نفسه (مفيش تسريب أسماء)', () {
    const path = 'chat-1/user-2/report.pdf';
    final key = MediaCache.keyFor(path);
    expect(key.contains('report'), isFalse);
    expect(key.contains('/'), isFalse);
    expect(key.length, 64, reason: 'sha256 hex');
  });
}

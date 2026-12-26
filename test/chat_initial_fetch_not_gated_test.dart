import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// القراءة الأولى للمحادثة لازم تحصل عند فتح الشات، **مش** شرط على نجاح
/// الـrealtime. لو القناة ما وصلتش لحالة `subscribed`، الشات كان بيفضل على
/// الكاش المحلي للأبد: رسايل موجودة في الداتابيز وقايمة المحادثات شايفاها،
/// وجهاز واحد بس مش شايفها — حتى بعد ريلود.
void main() {
  test('catchUp بيتنادى في onListen قبل/بغض النظر عن القناة', () {
    final source =
        File('lib/data/supabase_chat_repository.dart').readAsStringSync();
    final listenAt = source.indexOf('onListen: () {');
    expect(listenAt, greaterThan(0), reason: 'onListen موجود في watchMessages');
    final openChannelAt = source.indexOf('unawaited(openChannel());', listenAt);
    expect(openChannelAt, greaterThan(listenAt));
    final catchUpAt = source.indexOf('unawaited(catchUp());', listenAt);
    expect(catchUpAt, greaterThan(listenAt),
        reason: 'القراءة الأولى لازم تبدأ من onListen نفسه');
    expect(catchUpAt, lessThan(openChannelAt),
        reason: 'القراءة تبدأ قبل فتح القناة، مش بعد ما القناة تنجح');
  });

  test('حالة closed للقناة بتعمل catchUp زي channelError', () {
    final source =
        File('lib/data/supabase_chat_repository.dart').readAsStringSync();
    final errorAt = source.indexOf('RealtimeSubscribeStatus.channelError');
    expect(errorAt, greaterThan(0));
    final closedAt = source.indexOf('RealtimeSubscribeStatus.closed', errorAt);
    expect(closedAt, greaterThan(errorAt),
        reason: 'قناة اتقفلت لازم تعوّض من الداتابيز بدل ما تسيب الشات ناقص');
  });
}

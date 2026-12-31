import 'dart:io';
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// القراءة الأولى للمحادثة لازم تحصل عند فتح الشات، **مش** شرط على نجاح
/// الـrealtime. لو القناة ما وصلتش لحالة `subscribed`، الشات كان بيفضل على
/// الكاش المحلي للأبد: رسايل موجودة في الداتابيز وقايمة المحادثات شايفاها،
/// وجهاز واحد بس مش شايفها — حتى بعد ريلود.
///
/// التأكيد القديم كان بيقارن **مواضع النص** في الملف (`catchUp` قبل
/// `openChannel`). ده بيعدي لو الاتنين اتحطوا جوه شرط واحد، أو لو
/// `catchUp` اتنقل في فرع مش بيتنفذ: الترتيب النصي مايتغيّرش والسلوك يقع.
/// هنا بنفتح الستريم بمستودع على سيرفر مش موجود (القناة عمرها ما هتنجح) وبنعدّ
/// طلبات القراءة اللي خرجت فعلاً.
///
/// flutter test test/chat_initial_fetch_not_gated_test.dart

/// مستودع HTTP وهمي: بيسجّل كل طلب ويرجّع قايمة فاضية.
class _CountingClient extends http.BaseClient {
  final List<Uri> calls = <Uri>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls.add(request.url);
    final List<int> body = utf8.encode(jsonEncode(<dynamic>[]));
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      200,
      headers: <String, String>{'content-type': 'application/json'},
    );
  }
}

void main() {
  test('القراءة الأولى بتحصل من غير ما القناة تنجح', () async {
    final _CountingClient client = _CountingClient();
    // 127.0.0.1:1 = مفيش سيرفر ومفيش websocket: القناة عمرها ما توصل
    // لـ`subscribed`، وده بالظبط السيناريو اللي العيب كان بيحصل فيه.
    final SupabaseClient db =
        SupabaseClient('http://127.0.0.1:1', 'test-key', httpClient: client);
    final SupabaseChatRepository repo = SupabaseChatRepository(client: db);

    // عدد القراءات في اللحظة اللي القناة بلّغت فيها عن أول فشل. لو القراءة
    // الأولى معلّقة على القناة، الرقم ده هيبقى صفر: أول قراءة تبقى جاية من
    // مسار التعويض بعد الفشل، مش من فتح الشات.
    int readsAtFirstError = -1;
    final StreamSubscription<List<ChatMessage>> sub =
        repo.watchMessages('c1').listen(
              (List<ChatMessage> _) {},
              onError: (Object _) {
                if (readsAtFirstError < 0) {
                  readsAtFirstError = client.calls
                      .where((Uri u) => u.path.contains('/messages'))
                      .length;
                }
              },
            );
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(readsAtFirstError, greaterThanOrEqualTo(0),
        reason: 'القناة على سيرفر مش موجود لازم تفشل وتبلّغ');
    expect(readsAtFirstError, greaterThan(0),
        reason: 'القراءة الأولى لازم تكون خرجت **قبل** ما القناة تفشل — '
            'مش بعدها كتعويض. القناة هنا عمرها ما هتنجح');

    await sub.cancel();
  });

  // ⚠️ ده لسه فحص نص: حالة `closed` بتيجي من قناة حقيقية، ومفيش طريقة
  // توصلها من غير سوكيت. مش قادر أثبته سلوكيًا، فسايبه زي ما هو بدل ما
  // أحوّله لتست أضعف.
  test('حالة closed للقناة بتعمل catchUp زي channelError', () {
    final String source =
        File('lib/data/supabase_chat_repository.dart').readAsStringSync();
    final int errorAt = source.indexOf('RealtimeSubscribeStatus.channelError');
    expect(errorAt, greaterThan(0));
    final int closedAt =
        source.indexOf('RealtimeSubscribeStatus.closed', errorAt);
    expect(closedAt, greaterThan(errorAt),
        reason: 'قناة اتقفلت لازم تعوّض من الداتابيز بدل ما تسيب الشات ناقص');
  });
}

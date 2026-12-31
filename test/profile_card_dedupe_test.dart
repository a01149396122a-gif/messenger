import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// حارس: بطاقة بروفايل لنفس المستخدم بتتطلب **مرة واحدة** لو اتنين طلبوها
/// في نفس اللحظة.
///
/// قياس ٣١ ديسمبر (بناء ٣٦٩، إرسال رسالة واحدة): نداءين
/// `readable_profile_card` لنفس المستخدم في نفس المللي ثانية — واحد من
/// هيدر المحادثة وواحد من الفقاعة الجديدة. ده نفس عيب `message_reactions`
/// اللي اتصلح بـin-flight future، والعلاج هنا نفس الشكل.
///
/// flutter test test/profile_card_dedupe_test.dart

/// عميل HTTP وهمي: بيسجّل كل طلب ويرجّع قايمة فاضية (يعني مفيش بطاقة).
class _CountingClient extends http.BaseClient {
  final List<Uri> calls = <Uri>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls.add(request.url);
    final List<int> body = utf8.encode(jsonEncode(<dynamic>[]));
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      200,
      headers: <String, String>{
        // postgrest بيقرا الهيدرين دول من كل رد، وغياب `content-range`
        // كان بيرمي `Null check operator used on a null value` جوه
        // `postgrest_builder.dart` قبل ما التست يوصل لأي تأكيد.
        'content-type': 'application/json; charset=utf-8',
        'content-range': '0-0/0',
      },
    );
  }

  int get profileCardCalls => calls
      .where((Uri u) => u.path.contains('readable_profile_card'))
      .length;
}

void main() {
  test('نداءين متزامنين لنفس المستخدم → RPC واحدة', () async {
    final _CountingClient client = _CountingClient();
    final SupabaseChatRepository repo = SupabaseChatRepository(
      client: SupabaseClient('http://127.0.0.1:1', 'test-key',
          httpClient: client),
    );

    final List<Object?> results = await Future.wait(<Future<Object?>>[
      repo.profileCard('u-1'),
      repo.profileCard('u-1'),
    ]);

    expect(client.profileCardCalls, 1,
        reason: 'الاتنين كانوا بيروحوا نداءين متزامنين لنفس المستخدم');
    expect(results[0], isNull);
    expect(results[1], isNull);
  });

  test('بعد ما تخلص، الطلب الجاي بيروح للسيرفر تاني (مش كاش)', () async {
    final _CountingClient client = _CountingClient();
    final SupabaseChatRepository repo = SupabaseChatRepository(
      client: SupabaseClient('http://127.0.0.1:1', 'test-key',
          httpClient: client),
    );

    await repo.profileCard('u-1');
    await repo.profileCard('u-1');

    expect(client.profileCardCalls, 2,
        reason: 'الـin-flight بيتنضّف بعد ما يخلص، فمفيش كاش قديم');
  });

  test('مستخدمين مختلفين في نفس اللحظة → نداءين (مش واحد)', () async {
    final _CountingClient client = _CountingClient();
    final SupabaseChatRepository repo = SupabaseChatRepository(
      client: SupabaseClient('http://127.0.0.1:1', 'test-key',
          httpClient: client),
    );

    await Future.wait(<Future<Object?>>[
      repo.profileCard('u-1'),
      repo.profileCard('u-2'),
    ]);

    expect(client.profileCardCalls, 2,
        reason: 'الدمج للمفتاح نفسه بس، مش لكل المستخدمين');
  });
}

// عدّاد طلبات الشبكة على مستوى الـHTTP.
//
// ليه: الباتش بيدّعي إن إرسال رسالة واحدة كان بيطلع نفس طلب
// `message_reactions` مرتين، وإنه بقى مرة واحدة. «8 → 7» مش بيتقبل كلام —
// التست ده بيعدّ الطلبات اللي بتوصل لعميل HTTP محقون ويقارن.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// عميل HTTP بيعدّ الطلبات، وبيقدر يعلّقها عشان نضمن إنها متزامنة.
class _CountingClient extends http.BaseClient {
  final List<Uri> calls = <Uri>[];

  /// لو مش null، الطلب بيستنى لحد ما الـcompleter يتحل — كده الطلب
  /// التاني بيبدأ قبل ما الأول يخلص، وده اللي بيكشف التكرار.
  Completer<void>? hold;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls.add(request.url);
    final Completer<void>? gate = hold;
    if (gate != null) await gate.future;
    // PostgREST: قايمة فاضية = صفر ردود فعل.
    final List<int> body = utf8.encode(jsonEncode(<dynamic>[]));
    // `request` إلزامي عمليًا: postgrest 2.9.2 بيقرا
    // `response.request!.method` في `_parseResponse` (postgrest_builder.dart:462)،
    // وبيرمي Null check operator لو الـStreamedResponse مش حاططه — وده اللي
    // كان بيفشل التستات التلاتة قبل أي نداء حقيقي.
    return http.StreamedResponse(
      Stream<List<int>>.value(body),
      200,
      headers: <String, String>{'content-type': 'application/json'},
      request: request,
    );
  }
}

int _reactionCalls(_CountingClient client) =>
    client.calls.where((Uri u) => u.path.contains('message_reactions')).length;

void main() {
  test('نداءان متزامنان بنفس الرسايل = طلب شبكة واحد', () async {
    final _CountingClient client = _CountingClient()..hold = Completer<void>();
    final SupabaseClient db =
        SupabaseClient('http://127.0.0.1:1', 'test-key', httpClient: client);
    final SupabaseChatRepository repo = SupabaseChatRepository(client: db);

    final Future<Map<String, dynamic>> a =
        repo.loadReactions(chatId: 'c1', messageIds: const <String>['m1', 'm2']);
    final Future<Map<String, dynamic>> b =
        repo.loadReactions(chatId: 'c1', messageIds: const <String>['m1', 'm2']);
    client.hold!.complete();
    await Future.wait(<Future<Object?>>[a, b]);

    expect(_reactionCalls(client), 1,
        reason: 'طلبين متزامنين بنفس الرسايل لازم يتدمجوا في طلب واحد '
            '(قبل الباتش كانوا ٢)');
  });

  test('رسايل مختلفة = طلبين — التدميج مش بيسيب رد فعل يضيع', () async {
    final _CountingClient client = _CountingClient()..hold = Completer<void>();
    final SupabaseClient db =
        SupabaseClient('http://127.0.0.1:1', 'test-key', httpClient: client);
    final SupabaseChatRepository repo = SupabaseChatRepository(client: db);

    final Future<Map<String, dynamic>> a =
        repo.loadReactions(chatId: 'c1', messageIds: const <String>['m1']);
    final Future<Map<String, dynamic>> b =
        repo.loadReactions(chatId: 'c1', messageIds: const <String>['m2']);
    client.hold!.complete();
    await Future.wait(<Future<Object?>>[a, b]);

    expect(_reactionCalls(client), 2,
        reason: 'رسايل مختلفة لازم تطلع طلبين — التدميج للطلبات المتطابقة بس');
  });

  test('نداء تالي بعد ما الأول خلص = طلب جديد', () async {
    final _CountingClient client = _CountingClient();
    final SupabaseClient db =
        SupabaseClient('http://127.0.0.1:1', 'test-key', httpClient: client);
    final SupabaseChatRepository repo = SupabaseChatRepository(client: db);

    await repo.loadReactions(chatId: 'c1', messageIds: const <String>['m1']);
    await repo.loadReactions(chatId: 'c1', messageIds: const <String>['m1']);

    expect(_reactionCalls(client), 2,
        reason: 'مفيش نافذة زمنية: التدميج للطلبات الشغالة في نفس اللحظة بس');
  });
}

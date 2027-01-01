import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/domain/models/profile_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// حارس: بطاقة بروفايل لنفس المستخدم بتتطلب **مرة واحدة** لو اتنين طلبوها
/// في نفس اللحظة.
///
/// قياس ٣١ ديسمبر (بناء ٣٦٩، إرسال رسالة واحدة): نداءين
/// `readable_profile_card` لنفس المستخدم في نفس المللي ثانية — واحد من
/// هيدر المحادثة وواحد من الفقاعة الجديدة. نفس عيب `message_reactions`،
/// والعلاج هنا نفس الشكل: in-flight future لكل مفتاح.
///
/// التست بيحقن `debugProfileCardRpc` بدل ما يحاكي postgrest: محاكاة الـHTTP
/// محتاجة نسخة مطابقة من الـclient الداخلي وبتكسر مع كل تحديث، وإحنا عايزين
/// نقيس حاجة واحدة بس: النداء اتعمل مرة ولا مرتين.
///
/// flutter test test/profile_card_dedupe_test.dart
void main() {
  late SupabaseChatRepository repo;
  late int calls;

  setUp(() {
    calls = 0;
    SupabaseChatRepository.debugProfileCardRpc = (String uid) async {
      calls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return <dynamic>[];
    };
    // العميل مش بيتبعت عليه أي طلب: الخطّاف بياخد مكان النداء.
    repo = SupabaseChatRepository(
      client: SupabaseClient('http://127.0.0.1:1', 'test-key'),
    );
  });

  tearDown(() {
    SupabaseChatRepository.debugProfileCardRpc = null;
  });

  test('نداءين متزامنين لنفس المستخدم → RPC واحدة', () async {
    final List<ProfileCard?> results = await Future.wait(<Future<ProfileCard?>>[
      repo.profileCard('u-1'),
      repo.profileCard('u-1'),
    ]);

    expect(calls, 1, reason: 'الاتنين كانوا بيروحوا نداءين متزامنين');
    expect(results[0], isNull);
    expect(results[1], isNull);
  });

  test('بعد ما تخلص، الطلب الجاي بيروح للسيرفر تاني (مش كاش)', () async {
    await repo.profileCard('u-1');
    await repo.profileCard('u-1');

    expect(calls, 2, reason: 'الـin-flight بيتنضّف بعد ما يخلص، مفيش كاش قديم');
  });

  test('مستخدمين مختلفين في نفس اللحظة → نداءين (مش واحد)', () async {
    await Future.wait(<Future<ProfileCard?>>[
      repo.profileCard('u-1'),
      repo.profileCard('u-2'),
    ]);

    expect(calls, 2, reason: 'الدمج للمفتاح نفسه بس، مش لكل المستخدمين');
  });
}

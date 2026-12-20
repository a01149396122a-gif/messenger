import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_service.dart';

/// لينك قراءة مؤقت لمرفق.
///
/// [provider] و [expiresAt] مش زينة: المزوّد ممكن يتغير (Supabase ← B2)
/// واللينك بيموت. أي كود بيستخدم اللينك لازم يعرف الاتنين.
class MediaUrl {
  const MediaUrl({
    required this.url,
    required this.provider,
    required this.expiresAt,
  });

  final String url;
  final String provider;
  final DateTime expiresAt;

  bool get expired => DateTime.now().isAfter(expiresAt);
}

/// تخزين المرفقات.
///
/// القاعدة اللي كل حاجة مبنية عليها: **هوية المرفق هي المسار**
/// (`chat/<chat_id>/<user_id>/<file>`)، مش اللينك. اللينك بيتجاب وقت
/// الحاجة وبيموت بعد 15 دقيقة، فمينفعش يتخزن في كاش ولا في صف رسالة.
///
/// المزوّد الحالي Supabase. لما B2 يتفعّل، التنفيذ بيتغيّر من غير ما
/// تلمس أي شاشة، لأن كل الشاشات بتتكلم مع الواجهة دي أو مع المسار.
abstract class MediaStorage {
  /// بيرفع ويرجّع المسار (مش اللينك).
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
  });

  /// لينك قراءة صالح 15 دقيقة، أو null لو مش قادر.
  Future<MediaUrl?> readUrl(String path);

  /// حذف المرفق. عند B2 ده نداء للسيرفر، مش حذف من العميل.
  Future<void> delete(String path);
}

/// التنفيذ الحالي: باكت Supabase.
class SupabaseMediaStorage implements MediaStorage {
  SupabaseMediaStorage({SupabaseClient? client, this.bucket = 'chat-media'})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final String bucket;

  /// اللينكات بتعيش 15 دقيقة زي ما هتعيش على B2 — نفس السلوك في
  /// الاتنين معناه إن تجربة "اللينك مات" بتتصلح قبل التحويل مش بعده.
  static const Duration readUrlLifetime = Duration(minutes: 15);

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
  }) =>
      MediaService.instance.upload(chatId: chatId, uid: uid, media: media);

  @override
  Future<MediaUrl?> readUrl(String path) async {
    try {
      final signed = await _client.storage
          .from(bucket)
          .createSignedUrl(path, readUrlLifetime.inSeconds);
      if (signed.isEmpty) return null;
      return MediaUrl(
        url: signed,
        provider: 'supabase',
        expiresAt: DateTime.now().add(readUrlLifetime),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String path) async {
    await _client.storage.from(bucket).remove(<String>[path]);
  }
}

/// تنفيذ B2 — الهيكل جاهز، والتفعيل مستني الدوال على السيرفر.
///
/// الشكل اللي اتفقنا عليه: ثلاث دوال (رفع/قراءة/حذف)، كل واحدة بتتحقق من
/// الجلسة والعضوية، والرفع والحذف كمان بيتأكدوا إن مقطع المستخدم في
/// المسار هو صاحب الطلب.
class B2MediaStorage implements MediaStorage {
  B2MediaStorage({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  // ignore: unused_field
  final SupabaseClient _client;

  static const Duration readUrlLifetime = Duration(minutes: 15);

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
  }) async {
    // 1) نطلب لينك PUT موقّع للمسار
    // 2) نرفع البايتات على اللينك ده
    // 3) نرجّع المسار زي ما هو
    //
    // مش مفعّل: الدوال لسه مش منشورة. بنرمي خطأ واضح بدل ما نبعت
    // بايتات لمكان مش موجود.
    throw UnimplementedError('B2 media functions are not deployed yet');
  }

  @override
  Future<MediaUrl?> readUrl(String path) async {
    throw UnimplementedError('B2 media functions are not deployed yet');
  }

  @override
  Future<void> delete(String path) async {
    throw UnimplementedError('B2 media functions are not deployed yet');
  }
}

/// المزوّد الشغال دلوقتي. التحويل لـ B2 = تغيير السطر ده بعد ما الدوال
/// تتنشر وتتأكد.
final MediaStorage activeMediaStorage = SupabaseMediaStorage();

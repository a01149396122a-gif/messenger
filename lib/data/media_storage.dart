import 'dart:io';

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

/// تنفيذ B2: التطبيق بيطلب من السيرفر لينك PUT موقّع، وبعدين بيرفع
/// البايتات عليه. الهوية لسه المسار، والسيرفر هو اللي بيقرر مين له حق
/// الرفع (بيتحقق من الجلسة والعضوية ومقطع المستخدم في المسار).
///
/// لسه مش مفعّل: الدوال مش منشورة. الكود مكتوب عشان التحويل يبقى سطر
/// واحد، وأي فشل بيرجع خطأ واضح بدل ما يبعت بايتات لمكان مش موجود.
class B2MediaStorage implements MediaStorage {
  B2MediaStorage({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const Duration readUrlLifetime = Duration(minutes: 15);

  /// نفس شكل المسار الحالي بالحرف — مفيش حاجة في العميل بتتغير.
  static String pathFor({
    required String chatId,
    required String uid,
    required String name,
  }) {
    final safe = name.replaceAll(RegExp(r'[^\w\.\-]+'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return 'chat/$chatId/$uid/${stamp}_$safe';
  }

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
  }) async {
    final path = pathFor(chatId: chatId, uid: uid, name: media.name);
    final signed = await _client.functions.invoke(
      'media-upload-url',
      body: <String, dynamic>{
        'path': path,
        'content_type': media.mime,
      },
    );
    final data = signed.data;
    if (signed.status != 200 || data is! Map || data['url'] is! String) {
      throw StateError('media-upload-url failed (${signed.status})');
    }
    final url = Uri.parse(data['url'] as String);
    final headers = <String, String>{
      'Content-Type': media.mime,
      if (data['headers'] is Map)
        for (final entry in (data['headers'] as Map).entries)
          entry.key.toString(): entry.value.toString(),
    };

    final client = HttpClient();
    try {
      final request = await client.putUrl(url);
      headers.forEach(request.headers.set);
      request.headers.contentLength = media.size;
      await request.addStream(media.file.openRead());
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw StateError('B2 upload failed (${response.statusCode})');
      }
      await response.drain<void>();
    } finally {
      client.close();
    }
    return path;
  }

  @override
  Future<MediaUrl?> readUrl(String path) async {
    final response = await _client.functions.invoke(
      'media-read-url',
      body: <String, dynamic>{'path': path},
    );
    final data = response.data;
    if (response.status != 200 || data is! Map || data['url'] is! String) {
      return null;
    }
    return MediaUrl(
      url: data['url'] as String,
      provider: 'b2',
      expiresAt: DateTime.now().add(readUrlLifetime),
    );
  }

  @override
  Future<void> delete(String path) async {
    final response = await _client.functions.invoke(
      'media-delete',
      body: <String, dynamic>{'path': path},
    );
    if (response.status != 200) {
      throw StateError('media-delete failed (${response.status})');
    }
  }
}

/// المزوّد الشغال دلوقتي. التحويل لـ B2 = تغيير السطر ده بعد ما الدوال
/// تتنشر وتتأكد.
final MediaStorage activeMediaStorage = SupabaseMediaStorage();

import 'chat_list_cache.dart';
import 'local_message_store.dart';
import 'media_cache.dart';
import '../domain/models/message.dart';

/// تنظيف ما بعد مغادرة مجموعة.
///
/// القرار: الكاش المحلي بتاع المجموعة (الرسايل + ملفات الوسائط اللي نزّلتها)
/// بيتشال، والمحادثة بتتشال من كاش قايمة المحادثات. السجل على السيرفر ما
/// بيتلمسش: الرسايل اللي بعتها تفضل عند الباقيين، ولو رجعت للمجموعة تاني
/// بتشوف اللي بعد خروجك.
///
/// ليه الكاش؟ بعد الخروج مفيش صلاحية قراءة للمحادثة، فالصور والرسايل اللي
/// على الجهاز بتفضل مفتوحة من غير ما السيرفر يقدر يمنعها — وده اللي بيخلي
/// «خرجت» تبان كأنها ما حصلتش.
Future<int> purgeLeftChat({
  required String chatId,
  required String uid,
  LocalMessageStore? store,
  Future<void> Function(String path)? evictMedia,
  ChatListCache? listCache,
}) async {
  final local = store ?? LocalMessageStore();
  final evict = evictMedia ?? MediaCache.instance.evict;

  var purged = 0;
  try {
    final messages = await local.load(chatId);
    for (final message in messages) {
      for (final path in <String?>[
        message.attachmentPath,
        message.thumbnailPath,
      ]) {
        if (path == null || path.isEmpty) continue;
        try {
          await evict(path);
          purged++;
        } catch (_) {
          // ملف مش موجود أو مقفول: الباقي بيكمّل
        }
      }
    }
  } catch (_) {
    // الكاش مش حرج: لو القراءة فشلت بنكمل بالمسح
  }

  await local.clear(chatId);
  await (listCache ?? ChatListCache.instance).removeChat(uid, chatId);
  return purged;
}

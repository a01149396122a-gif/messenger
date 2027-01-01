import '../../data/local_message_store.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/message.dart';
import 'chat_list_preview.dart';

/// معاينة الصف من الكاش المحلي بدل صف السيرفر.
///
/// القايمة بتقرا آخر رسالة من `chat_list.last_message_text`، والحقل ده
/// (اللي بيتحدّث بترجرز من جدول `messages`) ما بيعرفش حاجتين محليتين:
///
/// ١) **«حذف عندي»**: الرسالة بتتشال من عندي بس، والسيرفر لسه شايفها آخر
///    رسالة في المحادثة. الصف كان بيفضل يعرضها بعد الحذف.
/// ٢) **رسالة في الكاش أحدث من صف السيرفر**: الصف بيتحدّث على السيرفر
///    لحظة وصول الرسالة، والكاش بيتحدّث أول ما الشات يتفتح — فبين اللحظتين
///    الصف بيعرض رسالة أقدم من آخر رسالة المستخدم شايفها.
///
/// الحالتين دول عيب عرض مش عيب بيانات: السيرفر صح في مكانه، والقايمة
/// بس محتاجة تقرا الرسايل المحلية زي ما شاشة المحادثة بتقراها.
///
/// القراءة هنا **رخيصة**: لكل محادثة بنقرا رقم صغير (`hseq_v1`) وبصمة
/// اللقطة (`hint_v1`)، والرسايل نفسها بتتفكّ للمحادثات اللي فيها تعارض
/// فعلي بس — عادةً صفر أو واحد في القايمة كلها.
class LocalPreviewSource {
  LocalPreviewSource({LocalMessageStore? store})
      : _store = store ?? LocalMessageStore();

  final LocalMessageStore _store;

  /// المعاينة اللي لازم تتغلب على صف السيرفر، أو `null` لو الصف صح.
  Future<ChatPreviewOverride?> resolve(ChatSummary chat) async {
    // ١) آخر رسالة في الصف هي نفسها اللي اتعمل عليها «حذف عندي»؟
    final hiddenSeq = await _store.loadHiddenSeq(chat.id);
    final lastIsHidden = hiddenSeq > 0 && hiddenSeq >= chat.seq;
    // ٢) الكاش فيه رسالة أحدث من صف السيرفر؟ (البصمة بتتكتب مع اللقطة
    //    وبتشيل المخفي، فأعلى `seq` فيها هو أعلى رسالة ظاهرة.)
    final hint = lastIsHidden ? null : await _store.loadHint(chat.id);
    final cacheIsAhead = hint != null && hint.maxSeq > chat.seq;
    if (!lastIsHidden && !cacheIsAhead) return null;
    // هنا بس بنفك الرسايل: [load] بيرجّع المعروض مرتّب بالـseq، بعد ما
    // يشيل المخفي واللي تحت `cleared_seq` والمنتهي — نفس فلاتر الشاشة.
    final List<ChatMessage> messages = await _store.load(chat.id);
    if (messages.isEmpty) return null;
    final ChatMessage last = messages.last;
    // مفيش تعارض: آخر رسالة ظاهرة هي نفسها آخر رسالة عند السيرفر.
    if (!lastIsHidden && last.seq <= chat.seq) return null;
    return ChatPreviewOverride(
      // المحذوف للجميع بيفضل «تم حذف هذه الرسالة» في مكانه زي الشات.
      text: last.deletedAt != null ? deletedMessageLabel : last.content,
      type: last.type,
      senderId: last.senderId,
    );
  }
}

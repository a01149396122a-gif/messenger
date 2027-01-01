import '../../design/numerals.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/message.dart';

/// النص اللي بيتخزّن مكان محتوى الرسالة المحذوفة (وممكن يجي معاه وقت).
const String deletedMessageLabel = kDeletedMessageText;

/// كل الصيغ اللي السيرفر/التريجرات القديمة بتخزّنها مكان الرسالة
/// المحذوفة. القايمة بتعرض [deletedMessageLabel] بس — عشان القايمة
/// والفقاعة يقولوا نفس الكلام.
const Set<String> deletedMessageMarkers = <String>{
  kDeletedMessageText,
  'رسالة محذوفة',
  'رسالة محدودة',
  '—',
};

/// أقصى طول لمعاينة رسالة واحدة — نفس حد السيرفر (`left(content, 140)`).
const int previewLimit = 140;

/// حروف مش محتوى: نقط، فواصل، شرطات، وعلامات. الرسالة اللي كلها
/// علامات زي دي مش رسالة، دي علامة مكان «مفيش نص».
final RegExp _punctuationOnly = RegExp(
  r'[\s.!?…،,؛;:\-–—_*#~^|\\/\u060C\u061B\u061F\u00BF\u00A1]+',
);

/// محارف اتجاه ومخفية: بتتبعت مع النص العربي أحيانًا وبتخلّي المعاينة
/// تبان فاضية وهي مش فاضية (أو العكس).
final RegExp _invisibleMarks = RegExp(r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');

final RegExp _whitespaceRun = RegExp(r'\s+');

/// اسم المرفق في المعاينة لما ملوش تعليق.
///
/// الرسالة اللي نوعها ميديا ومحتواها فاضي مش معناها «مفيش رسالة»: في
/// واتساب بتشوف «صورة» مش سطر فاضي، و«انت:» لوحدها أو «انت: .» مش
/// مفهومة خالص.
String mediaPreviewLabel(String? type) => switch (type) {
      'image' => 'صورة',
      'voice' => 'رسالة صوتية',
      'sticker' => 'ملصق',
      'poll' => 'استطلاع رأي',
      'file' => 'ملف',
      'video' => 'فيديو',
      _ => '',
    };

/// نص المعاينة لرسالة واحدة: سطر واحد، من غير سطور فاضية، ومن غير
/// علامات لوحدها.
///
/// بيرجّع نص فاضي لما الرسالة مفيهاش محتوى ولا نوع ميديا مفهوم — وساعتها
/// اللي بيستدعي بيكتب البديل («ابدأ الكلام» / عدد الأعضاء).
String messagePreviewText({String? type, required String content}) {
  final collapsed = content
      .replaceAll(_invisibleMarks, '')
      .replaceAll(_whitespaceRun, ' ')
      .trim();
  // «.» أو «…» أو «...» أو سطور فاضية: مفيش محتوى. ده اللي كان بيطلع
  // «انت: .» في القايمة — السيرفر كان بيخزّن نقطة مكان النص الفاضي.
  if (collapsed.isEmpty || collapsed.replaceAll(_punctuationOnly, '').isEmpty) {
    return mediaPreviewLabel(type);
  }
  if (collapsed.length <= previewLimit) return collapsed;
  return '${collapsed.substring(0, previewLimit)}…';
}

/// بيشيل اسم المرسل من أول المعاينة لو السيرفر حطّه جوه النص أصلًا.
///
/// السيرفر بيكوّن معاينة المجموعة بـ«عمر: أنا جاي بعد شوية»، والقايمة
/// بتحط اسم المرسل برضه، فكانت بتطلع «عمر: عمر: أنا جاي بعد شوية».
String? _stripLeadingSender(String preview, String senderName) {
  if (senderName.isEmpty) return null;
  for (final String sep in <String>[': ', ':', '：']) {
    final String prefix = '$senderName$sep';
    if (!preview.startsWith(prefix)) continue;
    final String rest = preview.substring(prefix.length).trim();
    if (rest.isNotEmpty) return rest;
  }
  return null;
}

/// معاينة الصف لما الكاش المحلي عنده الرسالة الصح بدل صف السيرفر.
///
/// القايمة بتاخد آخر رسالة من السيرفر، والسيرفر مش شايف «حذف عندي» ولا
/// الرسايل اللي لسه في الكاش. اللي بيبني المعاينة بياخد البديل ده لو
/// موجود بدل حقول الصف — نفس النص، نفس النوع، نفس المرسل، عشان «أنت:»
/// واسم المرسل في الجروب يفضلوا صح.
class ChatPreviewOverride {
  const ChatPreviewOverride({
    required this.text,
    required this.type,
    required this.senderId,
  });

  final String text;
  final String? type;
  final String? senderId;

  bool sameAs(ChatPreviewOverride? other) =>
      other != null &&
      other.text == text &&
      other.type == type &&
      other.senderId == senderId;
}

/// سطر المعاينة اللي تحت اسم المحادثة في القايمة.
///
/// اتشال من `_buildTile` عشان يتّختبر لوحده: العيب اللي كان فيه
/// («انت: .» على محادثة آخر رسالة فيها منك) مش عيب رسم، هو عيب
/// في النص اللي بيتكوّن هنا.
String chatListSubtitle({
  required ChatSummary chat,
  required String meId,
  required bool saved,
  String draft = '',
  ChatPreviewOverride? local,
}) {
  final preview = messagePreviewText(
    type: local?.type ?? chat.lastMessageType,
    content: local?.text ?? chat.lastMessageText,
  );
  final mine = (local?.senderId ?? chat.lastSenderId) == meId;
  final trimmedDraft = draft.trim();
  if (trimmedDraft.isNotEmpty) return 'مسودة: $trimmedDraft';
  // الرسالة المحذوفة في القايمة: واتساب بيقول «تم حذف هذه الرسالة» من غير
  // «أنت:» ومن غير الوقت. قبل كده كانت بتطلع «أنت: تم حذف هذه الرسالة ٢:١٢ م».
  // أي صيغة من صيغ «محذوفة» اللي جاية من السيرفر بتتطبع بالنص الموحّد.
  final String raw = chat.lastMessageText.trim();
  if (deletedMessageMarkers.contains(raw) ||
      preview.startsWith(deletedMessageLabel)) {
    return deletedMessageLabel;
  }
  if (preview.isEmpty) {
    if (saved) return 'ملاحظاتك ولينكاتك — بتتزامن على كل أجهزتك';
    if (chat.isGroup) return Ar.membersLabel(chat.members.length);
    return 'ابدأ الكلام';
  }
  // رسالة نظام: النص نفسه بيقول اللي حصل، وواتساب ما بيحطّش «اسم:» قبله
  // (ولا «أنت:»). قبل كده كان بيتحط اسم المرسل، واللي خرج بقى مش عضو في
  // المجموعة فكان بيطلع «حساب محذوف: خرج من المجموعة».
  if (chat.lastMessageType == 'system') return preview;
  final String senderName =
      chat.isGroup ? chat.nameOf(local?.senderId ?? chat.lastSenderId ?? '') : '';
  // في المجموعة: المعاينة ممكن تيجي وفيها اسم المرسل من السيرفر، فبنشيله
  // عشان مايتكررش مرتين.
  final String body = (!mine && senderName.isNotEmpty)
      ? (_stripLeadingSender(preview, senderName) ?? preview)
      : preview;
  final senderPrefix =
      mine ? 'أنت: ' : (chat.isGroup ? '$senderName: ' : '');
  return '$senderPrefix$body';
}

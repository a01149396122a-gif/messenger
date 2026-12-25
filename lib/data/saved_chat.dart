import '../domain/models/chat_summary.dart';

/// «الرسائل المحفوظة» — محادثة مع نفسك.
///
/// واتساب بيسميها Message yourself: مكان تحط فيه لينك أو ملاحظة أو صورة
/// وترجع تلاقيها. عندنا مفيش نوع محادثة جديد في الداتابيز (النوعين
/// direct و group بس، وقيد في السكيما بيمنع نوع تالت من غير ترحيل)،
/// فبنستخدم **جروب بعضو واحد** — أنا. نفس الشيء اللي واتساب بيعمله
/// تقنيًا: محادثة ليها صف وعضوية، فالرسايل بتتزامن على كل الأجهزة
/// وتشتغل معاها كل الميزات (رد، تحويل، مرفقات) من غير مسار خاص.
///
/// التمييز: جروب عنوانه [title] وعضو واحد بس هو أنا.
class SavedChat {
  const SavedChat._();

  static const String title = 'الرسائل المحفوظة';

  /// هل المحادثة دي هي المحفوظات؟
  static bool isSaved(ChatSummary chat, String meId) {
    if (!chat.isGroup) return false;
    if (chat.members.length != 1) return false;
    if (chat.members.first.userId != meId) return false;
    return chat.title.trim() == title;
  }

  /// أول محادثة محفوظات في القايمة، أو null.
  static ChatSummary? find(List<ChatSummary> chats, String meId) {
    for (final chat in chats) {
      if (isSaved(chat, meId)) return chat;
    }
    return null;
  }
}

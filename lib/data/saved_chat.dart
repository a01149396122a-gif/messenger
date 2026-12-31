import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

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
/// عنوان محادثة «الرسائل المحفوظة» — ثابت على مستوى البيانات كمان عشان
/// طبقة الريبو تقدر تميّز الحالة دي من غير ما تعرف الواجهة.
const String savedChatTitle = 'الرسائل المحفوظة';

class SavedChat {
  const SavedChat._();

  static const String title = savedChatTitle;

  /// id المحادثة لكل مستخدم — بيتقرا مرة عند فتح القايمة.
  ///
  /// الاعتماد على العنوان لوحده كان معناه إن المستخدم لو غيّر اسم
  /// المحفوظات، الفتحة الجاية ما تلاقيهاش وبتعمل واحدة تانية فاضية.
  static final Map<String, String> _ids = <String, String>{};

  static String _key(String meId) => 'saved_chat_v1_$meId';

  /// بيقرا الـid المحفوظ للمستخدم (مرة واحدة لكل عملية).
  static Future<String?> loadId(String meId) async {
    final cached = _ids[meId];
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_key(meId));
      if (id != null && id.isNotEmpty) _ids[meId] = id;
      return id;
    } catch (_) {
      return null;
    }
  }

  /// بيسجّل المحادثة كـ«محفوظات» للمستخدم.
  /// للاختبارات: نمسح الذاكرة المؤقتة بين تستات.
  @visibleForTesting
  static void resetForTest() => _ids.clear();

  static Future<void> remember(String meId, String chatId) async {
    _ids[meId] = chatId;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(meId), chatId);
    } catch (_) {
      // التخزين مش متاح: بنفضل على مطابقة العنوان.
    }
  }

  /// بيتنادى عند الخروج عشان حساب تاني ما يورثش الـid.
  static void forget(String meId) => _ids.remove(meId);

  /// هل المحادثة دي هي المحفوظات؟
  static bool isSaved(ChatSummary chat, String meId) {
    // العلامة من السيرفر (`chats.is_saved`, patch_188) هي الحقيقة لما
    // تكون موجودة. العنوان و`_ids` بديل للنسخ اللي لسه من غير العمود.
    if (chat.isSaved) return true;
    if (!chat.isGroup) return false;
    if (chat.members.length != 1) return false;
    if (chat.members.first.userId != meId) return false;
    // الـid المحفوظ أولًا (بيصمد لو الاسم اتغيّر)، والعنوان بديل لما
    // المفتاح لسه ما اتكتبش.
    final id = _ids[meId];
    if (id != null && id.isNotEmpty) return chat.id == id;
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

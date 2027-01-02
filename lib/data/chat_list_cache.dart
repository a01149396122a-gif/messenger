import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/chat_summary.dart';

/// آخر نسخة من قايمة المحادثات، محفوظة على الجهاز.
///
/// ليه: من غيرها فتح التطبيق والنت مقطوع كان بيوقّف على شاشة خطأ فاضية،
/// والمستخدم مش قادر يوصل للرسايل المستنية اللي في الطابور أصلًا. بكاش
/// القايمة بيفتح على محادثاته، يفتح الشات، ويشوف رسالته المستنية.
class ChatListCache {
  ChatListCache._();

  static final ChatListCache instance = ChatListCache._();

  static const String _keyPrefix = 'chat_list_cache_v1_'; // design-lint: ok

  String _key(String uid) => '$_keyPrefix$uid';

  /// آخر بصمة اتكتبت لكل مستخدم: لو القايمة ما اتغيّرتش، مفيش داعي
  /// نكوّدها على isolate تاني ونكتبها على الديسك من جديد.
  ///
  /// النداء ده بيجي بعد كل تحميل قايمة — وكل رجوع من شات بيعمل تحميل.
  /// قبل كده كل رجوع من شات كان بيفتح isolate ويكتب ملف الإعدادات من
  /// غير ما حاجة اتغيّرت.
  final Map<String, String> _lastSignature = <String, String>{};

  /// عدّاد تشخيص للاختبارات: كام مرة الكتابة اتنفذت فعلًا.
  static int debugSaves = 0;

  static void debugReset() => debugSaves = 0;

  /// بصمة رخيصة للقايمة من غير ترميز JSON ومن غير isolate.
  static String _signatureOf(List<ChatSummary> chats) {
    final buffer = StringBuffer();
    for (final chat in chats) {
      buffer
        ..write(chat.id)
        ..write(':')
        ..write(chat.seq)
        ..write(':')
        ..write(chat.unreadCount)
        ..write(':')
        ..write(chat.myLastReadSeq)
        ..write(':')
        ..write(chat.title)
        ..write(':')
        // البصمة لازم تشمل أي حقل بيظهر في الصف: من غير النص الأخير ونوعه
        // وصورة المحادثة والصلاحيات، تعديل الرسالة الأخيرة أو تغيير الصورة
        // أو منع الإرسال ما كانش بيعتبر تغيير — والكاش ما بيتكتبش، فالقايمة
        // بتفضل بنسخة قديمة لحد ما حاجة تانية تغيّر البصمة.
        ..write(chat.lastMessageText)
        ..write(':')
        ..write(chat.lastMessageType ?? '')
        ..write(':')
        // آخر مرسل: العلامة ✓/✓✓ بتتحسب منه، فتغيّره لوحده لازم يكتب الكاش
        // من جديد — وإلا الصف بيفضل بعلامة قديمة لحد ما حقل تاني يتغيّر.
        ..write(chat.lastSenderId ?? '')
        ..write(':')
        ..write(chat.photoUrl ?? '')
        ..write(':')
        ..write(chat.sendPermission ?? '')
        ..write(':')
        ..write(chat.addPermission ?? '')
        ..write(';');
    }
    return buffer.toString();
  }

  Future<void> save(String uid, List<ChatSummary> chats) async {
    try {
      final signature = _signatureOf(chats);
      if (_lastSignature[uid] == signature) return;
      final prefs = await SharedPreferences.getInstance();
      // الترميز على isolate تاني: النداء ده بيجي بعد رد `chat_list` مباشرة،
      // وقايمة كبيرة بتتحوّل لـJSON على الـUI isolate قبل `setState`.
      final raw = await compute(_encodeChats, chats);
      await prefs.setString(_key(uid), raw);
      _lastSignature[uid] = signature;
      debugSaves++;
    } catch (_) {
      // الكاش رفاهية: فشل الكتابة مش بيمنع القايمة
    }
  }

  /// تحديث محادثة واحدة في الكاش بعد تغيير دور أو مالك.
  ///
  /// الكاش كان بيفضل بأدوار قديمة بعد أي تغيير: أول فتح لمعلومات المجموعة
  /// بيعرض النسخة المخزّنة، وبعدها نسخة السيرفر. لو مالك سلّم الملكية،
  /// النسخة القديمة (هو مالك) والجديدة (التاني مالك) ممكن يتعرضوا مع بعض
  /// — وده اللي بيتشاف كأن فيه مالكين اتنين.
  ///
  /// بيتنادى من كل مكان بيغيّر دور أو مالك أو يشيل عضو — مش من التسليم بس.
  Future<void> upsert(String uid, ChatSummary chat) async {
    try {
      // `load` بيرجّع قايمة ثابتة (const) لما الكاش فاضي، فالتعديل عليها
      // بيرمي — لازم نسخة قابلة للتعديل.
      final List<ChatSummary> list = List<ChatSummary>.of(await load(uid));
      final int index = list.indexWhere((ChatSummary c) => c.id == chat.id);
      if (index >= 0) {
        list[index] = chat;
      } else {
        list.insert(0, chat);
      }
      _lastSignature.remove(uid);
      await save(uid, list);
    } catch (_) {
      // الكاش رفاهية: فشل التحديث مش بيمنع العملية نفسها
    }
  }

  /// وقت تسجيل الخروج: كاش القايمة بتاع المستخدم ده بيتشال.
  ///
  /// من غيره، حساب تاني بيدخل على نفس الجهاز بيفتح على قايمة محادثات
  /// حساب الأول (أسماء وصور وأرقام) قبل ما السيرفر يرد.
  Future<void> clear(String uid) async {
    _lastSignature.remove(uid);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(uid));
    } catch (_) {
      // الكاش رفاهية: فشل المسح مش بيمنع الخروج
    }
  }

  /// بيشيل محادثة واحدة من الكاش من غير ما يمسح الباقي.
  ///
  /// بيتنادى بعد الخروج من مجموعة: القايمة الجاية من السيرفر مش هتحتويها،
  /// لكن الكاش القديم كان بيفضل يعرضها (والمستخدم بيدوس عليها فيلاقي
  /// «مش عضو»). القايمة اللي في الذاكرة بتتحدّث لوحدها من الـload.
  Future<void> removeChat(String uid, String chatId) async {
    _lastSignature.remove(uid);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(uid);
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return;
      final next = await compute(_removeChatFromCache, <String>[raw, chatId]);
      if (next == null) return;
      await prefs.setString(key, next);
    } catch (_) {
      // الكاش رفاهية: فشل الشيل مش بيمنع الخروج
    }
  }

  /// بيفضّي معاينة محادثة واحدة في الكاش (مسح المحادثة).
  ///
  /// ليه: الكاش بيتكتب بعد رد `chat_list` بس، و«امسح المحادثة» بيتمسح على
  /// السيرفر فورًا — لكن لو التطبيق اتقفل قبل ما القايمة تتحمّل تاني (أو
  /// الفتحة الجاية فتحت من غير نت)، الكاش لسه فيه النص القديم، والصف بيعرضه
  /// لحد ما الرد يوصل. النص اللي المستخدم مسحه ما ينفعش يفضل مخزّن على
  /// الجهاز أصلًا: `chat_list` هو مصدر المعاينة، والكاش نسخة منه بس.
  Future<void> clearPreview(String uid, String chatId) async {
    _lastSignature.remove(uid);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(uid);
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return;
      final next = await compute(_blankPreviewInCache, <String>[raw, chatId]);
      if (next == null) return;
      await prefs.setString(key, next);
    } catch (_) {
      // الكاش رفاهية: فشل التفضية مش بيمنع المسح
    }
  }

  /// بيمسح كاش قايمة المحادثات لكل المستخدمين على الجهاز.
  Future<void> clearAll() async {
    _lastSignature.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((k) => k.startsWith(_keyPrefix))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش حاجة تتشال
    }
  }

  Future<List<ChatSummary>> load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(uid));
      if (raw == null || raw.isEmpty) return const <ChatSummary>[];
      // الفك على isolate تاني: القايمة بتتحوّل لـ[ChatSummary] عند الإقلاع
      // وعند فشل الشبكة، والاتنين على مسار الرسم.
      return await compute(_decodeChats, raw);
    } catch (_) {
      return const <ChatSummary>[];
    }
  }
}

/// ترميز قايمة المحادثات — بيتنفّذ على isolate تاني.
String _encodeChats(List<ChatSummary> chats) =>
    jsonEncode(chats.map((c) => c.toMap()).toList());

/// فك قايمة المحادثات المحفوظة — بيتنفّذ على isolate تاني.
List<ChatSummary> _decodeChats(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! List) return const <ChatSummary>[];
  return decoded
      .whereType<Map>()
      .map((m) => ChatSummary.fromMap(Map<String, dynamic>.from(m)))
      .toList();
}

/// الكاش بعد تفضية معاينة محادثة واحدة (نص JSON)، أو null لو المحادثة مش
/// موجودة فيه — بيتنفّذ على isolate تاني زي باقي عمليات الكاش.
String? _blankPreviewInCache(List<String> args) {
  final raw = args[0];
  final chatId = args[1];
  final decoded = jsonDecode(raw);
  if (decoded is! List) return null;
  var changed = false;
  final rows = <Map<String, dynamic>>[];
  for (final item in decoded) {
    if (item is! Map) continue;
    final row = Map<String, dynamic>.from(item);
    if (row['id'] == chatId &&
        ((row['last_message_text'] as String?) ?? '').isNotEmpty) {
      row['last_message_text'] = '';
      row.remove('last_message_type');
      changed = true;
    }
    rows.add(row);
  }
  if (!changed) return null;
  return jsonEncode(rows);
}

/// الكاش بعد شيل محادثة واحدة (نص JSON)، أو null لو المحادثة مش موجودة
/// فيه — بيتنفّذ على isolate تاني، فالفك والترميز مش على الـUI isolate.
String? _removeChatFromCache(List<String> args) {
  final raw = args[0];
  final chatId = args[1];
  final decoded = jsonDecode(raw);
  if (decoded is! List) return null;
  final kept = <Map<String, dynamic>>[
    for (final item in decoded)
      if (item is Map && item['id'] != chatId)
        Map<String, dynamic>.from(item),
  ];
  if (kept.length == decoded.length) return null;
  return jsonEncode(kept);
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'contact_match_service.dart';

/// بوابة تحديث دفتر الجهات + آخر نتيجة مطابقة محفوظة.
///
/// **المشكلة اللي بتحلها:** كل فتح لشاشة جهات الاتصال، وكل فتح لمجموعة
/// جديدة، وكل ضغطة على «من الأصحاب» كانوا بيقروا دفتر الجهاز ويعيدوا
/// المطابقة مع السيرفر. دفتر ١٥٠٠ جهة = لحد ٣٠٠٠ بصمة في المرة، وسقف
/// السيرفر ٢٥٠٠٠ بصمة في اليوم للمستخدم (patch_087) — يعني المطابقة كانت
/// بتقف بعد حوالي ٨ مرات، وفشلها كان بيتبلع في صمت فبتختفي علامة
/// «عنده حساب» من غير أي رسالة.
///
/// **اللي بتعمله:** بتخزن وقت آخر مزامنة ووقت آخر مطابقة، ونتيجة المطابقة
/// نفسها، فالشاشة بتفتح من المحلي على طول. التحديث بيحصل مرة كل [window]
/// أو لما المستخدم يدوس بنفسه.
///
/// **مش بتغيّر شكل تخزين الدفتر:** الدفتر لسه في [ContactsStore] زي ما هو،
/// ودي مفاتيح منفصلة جنبه.
class ContactsRefresh {
  ContactsRefresh({SharedPreferences? prefs}) : _prefs = prefs;

  static final ContactsRefresh instance = ContactsRefresh();

  /// كل قد إيه نعيد قراءة دفتر الجهاز والمطابقة من غير ما المستخدم يطلب.
  static const Duration window = Duration(hours: 24);

  static const String lastMatchKey = 'contacts.last_match_at';
  static const String lastSyncKey = 'contacts.last_sync_at';
  static const String matchesKey = 'contacts.matches.v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// مفتاح المطابقة لكل حساب على حدة: حساب تاني على نفس الجهاز مايشوفش
  /// نتيجة مطابقة الأول.
  String _matchesKeyFor(String? uid) =>
      (uid == null || uid.isEmpty) ? matchesKey : '${matchesKey}_$uid';

  Future<DateTime?> _readAt(String key) async {
    final SharedPreferences prefs = await _store;
    final int? at = prefs.getInt(key);
    if (at == null || at <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(at);
  }

  Future<DateTime?> lastMatchedAt() => _readAt(lastMatchKey);

  Future<DateTime?> lastSyncedAt() => _readAt(lastSyncKey);

  /// فات [window] من آخر مزامنة (أو مفيش مزامنة قبل كده).
  Future<bool> shouldSync({bool force = false, DateTime? now}) async {
    if (force) return true;
    final DateTime? at = await lastSyncedAt();
    if (at == null) return true;
    return (now ?? DateTime.now()).difference(at) >= window;
  }

  Future<void> markMatched({DateTime? now}) async {
    final SharedPreferences prefs = await _store;
    await prefs.setInt(
        lastMatchKey, (now ?? DateTime.now()).millisecondsSinceEpoch);
  }

  Future<void> markSynced({DateTime? now}) async {
    final SharedPreferences prefs = await _store;
    await prefs.setInt(
        lastSyncKey, (now ?? DateTime.now()).millisecondsSinceEpoch);
  }

  /// نتيجة آخر مطابقة: بصمة الرقم → الحساب.
  ///
  /// فاضية معناها «لسه ما عملناش مطابقة»، مش «مفيش حد على التطبيق». الفرق
  /// ده هو اللي كان بيخلي الشاشة تعيد المطابقة كل فتح عشان تعرف مين عنده
  /// حساب.
  Future<Map<String, ContactMatch>> cachedMatches(String? uid) async {
    final SharedPreferences prefs = await _store;
    final String? raw = prefs.getString(_matchesKeyFor(uid));
    if (raw == null || raw.isEmpty) return <String, ContactMatch>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return <String, ContactMatch>{};
      final Map<String, ContactMatch> out = <String, ContactMatch>{};
      for (final Object? row in decoded) {
        final ContactMatch? match = _matchFromJson(row);
        if (match != null && match.hash != null) out[match.hash!] = match;
      }
      return out;
    } catch (_) {
      // محفوظ تالف أو من إصدار قديم: بنتجاهله ونعيد المطابقة من الأول.
      return <String, ContactMatch>{};
    }
  }

  Future<void> saveMatches(
      String? uid, Map<String, ContactMatch> matches) async {
    final SharedPreferences prefs = await _store;
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[
      for (final MapEntry<String, ContactMatch> entry in matches.entries)
        <String, Object?>{
          'h': entry.key,
          'u': entry.value.userId,
          'n': entry.value.username,
          'd': entry.value.displayName,
        },
    ];
    await prefs.setString(_matchesKeyFor(uid), jsonEncode(rows));
  }

  Future<void> clearMatches(String? uid) async {
    final SharedPreferences prefs = await _store;
    await prefs.remove(_matchesKeyFor(uid));
  }

  static ContactMatch? _matchFromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? hash = raw['h'];
    final Object? userId = raw['u'];
    if (hash is! String || hash.isEmpty) return null;
    if (userId is! String || userId.isEmpty) return null;
    return ContactMatch(
      userId: userId,
      username: raw['n'] is String ? raw['n']! as String : '',
      displayName: raw['d'] is String ? raw['d']! as String : '',
      contactName: '',
      hash: hash,
    );
  }
}

import 'package:shared_preferences/shared_preferences.dart';

/// سجل الرسايل اللي اتعرض عنها إشعار.
///
/// ليه؟ عندنا مسارين مستقلين ممكن يعرضوا إشعار لنفس الرسالة:
///   1) مسار الريل تايم جوه التطبيق (NotificationService) — فيه اسم المرسل ونص.
///   2) مسار FCM من السيرفر — بيوصل لما التطبيق مش قادر يسمع السوكيت.
///
/// الاتنين بيتنافسوا على نفس المفتاح (`chatId:seq`) في السجل ده، واللي
/// بياخده الأول هو اللي بيعرض. التاني بيسكت. يعني رسالة واحدة = إشعار واحد،
/// من غير ما نعتمد على التوقيت.
class NotifiedLog {
  NotifiedLog._();

  static final NotifiedLog instance = NotifiedLog._();

  static const String _key = 'notified_msgs_v1';
  static const int _cap = 300;

  List<String>? _ids;

  /// مفتاح الإشعار: محادثة + seq. الاتنين معروفين في المسارين،
  /// فمش محتاجين نعتمد على id الرسالة (مش موجود في payload الـ FCM).
  static String keyFor({required String chatId, required int seq}) =>
      '$chatId:$seq';

  /// مفتاح بالرسالة نفسها — السيرفر الجديد بيبعت `message_id`،
  /// والمسار المحلي عنده نفس الـ id، فالمفتاح ده بيوحّد الاتنين.
  static String keyForMessage(String messageId) => 'msg:$messageId';

  Future<List<String>> _load() async {
    final cached = _ids;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      _ids = prefs.getStringList(_key) ?? <String>[];
    } catch (_) {
      _ids = <String>[];
    }
    return _ids!;
  }

  /// true لو إحنا أول واحد بيحاول يعرض إشعار للرسالة دي.
  Future<bool> claim(String key) => claimAny(<String>[key]);

  /// بتحجز كل مفاتيح الرسالة مرة واحدة (id الرسالة + محادثة:seq).
  ///
  /// ليه؟ مسار الريل تايم ومسار FCM ممكن يكون معاهم مفاتيح مختلفة
  /// للرسالة الواحدة، فلو كل واحد حجز مفتاحه بس، ممكن يطلعوا إشعارين.
  /// بحجز الاتنين، أول مسار ياخدهم بيمنع التاني أيًا كان اللي معاه.
  Future<bool> claimAny(List<String> keys) async {
    final wanted = <String>{
      for (final key in keys)
        if (key.isNotEmpty) key,
    }.toList();
    if (wanted.isEmpty) return false;
    final ids = await _load();
    if (wanted.any(ids.contains)) return false;
    ids.addAll(wanted);
    if (ids.length > _cap) {
      ids.removeRange(0, ids.length - _cap);
    }
    await _save(ids);
    return true;
  }

  /// لو العرض نفسه فشل، بنرجّع المفتاح عشان محاولة تانية تقدر تعرض.
  Future<void> release(String key) => releaseAll(<String>[key]);

  Future<void> releaseAll(List<String> keys) async {
    final ids = await _load();
    var changed = false;
    for (final key in keys) {
      if (ids.remove(key)) changed = true;
    }
    if (changed) await _save(ids);
  }

  /// عند تسجيل الخروج — الحساب بيتغيّر، فالسجل القديم مش مفيد.
  Future<void> clear() async {
    _ids = <String>[];
    await _save(_ids!);
  }

  Future<void> _save(List<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, ids);
    } catch (_) {
      // لو الحفظ فشل، السجل في الذاكرة لسه شغال للجلسة دي
    }
  }
}
import 'package:shared_preferences/shared_preferences.dart';

/// سجل الرسايل اللي اتعرض عنها إشعار.
///
/// ليه؟ عندنا مسارين مستقلين ممكن يعرضوا إشعار لنفس الرسالة:
///   1) مسار الريل تايم جوه التطبيق (NotificationService) — فيه اسم المرسل ونص.
///   2) مسار FCM من السيرفر — بيوصل لما التطبيق مش قادر يسمع السوكيت.
///
/// الاتنين بيتنافسوا على نفس المفتاح (`chatId:seq`) في السجل ده، واللي
/// بياخده الأول هو اللي بيعرض. التاني بيسكت. يعني رسالة واحدة = إشعار واحد،
/// من غير ما نعتمد على التوقيت.
class NotifiedLog {
  NotifiedLog._();

  static final NotifiedLog instance = NotifiedLog._();

  static const String _key = 'notified_msgs_v1';
  static const int _cap = 300;

  List<String>? _ids;

  /// مفتاح الإشعار: محادثة + seq. الاتنين معروفين في المسارين،
  /// فمش محتاجين نعتمد على id الرسالة (مش موجود في payload الـ FCM).
  static String keyFor({required String chatId, required int seq}) =>
      '$chatId:$seq';

  Future<List<String>> _load() async {
    final cached = _ids;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      _ids = prefs.getStringList(_key) ?? <String>[];
    } catch (_) {
      _ids = <String>[];
    }
    return _ids!;
  }

  /// true لو إحنا أول واحد بيحاول يعرض إشعار للرسالة دي.
  Future<bool> claim(String key) async {
    if (key.isEmpty) return false;
    final ids = await _load();
    if (ids.contains(key)) return false;
    ids.add(key);
    if (ids.length > _cap) {
      ids.removeRange(0, ids.length - _cap);
    }
    await _save(ids);
    return true;
  }

  /// لو العرض نفسه فشل، بنرجّع المفتاح عشان محاولة تانية تقدر تعرض.
  Future<void> release(String key) async {
    final ids = await _load();
    if (ids.remove(key)) await _save(ids);
  }

  /// عند تسجيل الخروج — الحساب بيتغيّر، فالسجل القديم مش مفيد.
  Future<void> clear() async {
    _ids = <String>[];
    await _save(_ids!);
  }

  Future<void> _save(List<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, ids);
    } catch (_) {
      // لو الحفظ فشل، السجل في الذاكرة لسه شغال للجلسة دي
    }
  }
}

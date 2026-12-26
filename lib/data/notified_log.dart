import 'dart:async';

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

  /// صفّ العمليات على سلسلة واحدة.
  ///
  /// [claimAny] قراءة-تعديل-كتابة: بتقرا القايمة، بتستنى (`await`) على
  /// القراءة، وبعدين بتضيف وبتحفظ. مسارين مستقلين (الريل تايم وFCM)
  /// بيحاولوا يحجزوا نفس الرسالة في نفس اللحظة: الاتنين بيقروا القايمة
  /// قبل ما التاني يكتب، فالاتنين بيلاقوا المفتاح غايب والاتنين بيعرضوا
  /// إشعار. القراءة `fresh` من الديسك مش ذرّية، فمن غير الصف ده الحجز
  /// مش مضمون مهما كانت القراءة حديثة.
  Future<void> _chain = Future<void>.value();

  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _chain = _chain.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  /// مفتاح الإشعار: محادثة + seq. الاتنين معروفين في المسارين،
  /// فمش محتاجين نعتمد على id الرسالة (مش موجود في payload الـ FCM).
  static String keyFor({required String chatId, required int seq}) =>
      '$chatId:$seq';

  /// مفتاح بالرسالة نفسها — السيرفر الجديد بيبعت `message_id`،
  /// والمسار المحلي عنده نفس الـ id، فالمفتاح ده بيوحّد الاتنين.
  static String keyForMessage(String messageId) => 'msg:$messageId';

  Future<List<String>> _load({bool fresh = false}) async {
    final cached = _ids;
    if (cached != null && !fresh) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      // السجل ده بيتكتب من أكتر من isolate: معالج إشعارات الخلفية
      // (FCM والتطبيق مقفول) بيكتب على الديسك في isolate تاني. الكاش في
      // الذاكرة مش هيشوف اللي اتكتب هناك، ولما التطبيق يرجع للمقدمة
      // مسار الريل تايم يقدر يعرض نفس الرسالة تاني — إشعار مكرر. عشان
      // كده بنعيد القراءة من الديسك قبل أي حجز.
      if (fresh) {
        try {
          await prefs.reload();
        } catch (_) {
          // reload مش مدعوم في بعض البيئات — بنكمل باللي في الديسك
        }
      }
      _ids = prefs.getStringList(_key) ?? <String>[];
    } catch (_) {
      _ids ??= <String>[];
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
  Future<bool> claimAny(List<String> keys) => _serialize(() => _claimAny(keys));

  Future<bool> _claimAny(List<String> keys) async {
    final wanted = <String>{
      for (final key in keys)
        if (key.isNotEmpty) key,
    }.toList();
    if (wanted.isEmpty) return false;
    final ids = await _load(fresh: true);
    if (wanted.any(ids.contains)) return false;
    ids.addAll(wanted);
    if (ids.length > _cap) {
      ids.removeRange(0, ids.length - _cap);
    }
    await _save(ids);
    return true;
  }

  /// لو العرض نفسه فشل، بنرجّع المفتاح عشان محاولة تانية تقدر تعرض.
  Future<void> release(String key) =>
      _serialize(() => _releaseAll(<String>[key]));

  Future<void> releaseAll(List<String> keys) =>
      _serialize(() => _releaseAll(keys));

  Future<void> _releaseAll(List<String> keys) async {
    final ids = await _load(fresh: true);
    var changed = false;
    for (final key in keys) {
      if (ids.remove(key)) changed = true;
    }
    if (changed) await _save(ids);
  }

  /// عند تسجيل الخروج — الحساب بيتغيّر، فالسجل القديم مش مفيد.
  Future<void> clear() => _serialize(_clear);

  Future<void> _clear() async {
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

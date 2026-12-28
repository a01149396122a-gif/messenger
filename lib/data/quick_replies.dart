import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الردود السريعة: نصوص جاهزة المستخدم بيكتبها مرة وبيلزقها في المحادثة
/// بضغطة (نفس فكرة «ردود سريعة» في واتساب بيزنس).
///
/// التخزين محلي على الجهاز: الردود كلام المستخدم نفسه، ومفيش جدول ليها في
/// السيرفر.
class QuickRepliesStore {
  QuickRepliesStore._();

  static final QuickRepliesStore instance = QuickRepliesStore._();

  static const String storageKey = 'chat.quick_replies.v1';

  /// أطول رد معقول — الرسالة نفسها ليها حدود على السيرفر، ومش عايزين
  /// نسمح بحاجة هتترفض عند الإرسال.
  static const int maxLength = 500;

  final ValueNotifier<List<String>> replies =
      ValueNotifier<List<String>>(const <String>[]);

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String>? raw = prefs.getStringList(storageKey);
      if (raw == null) return;
      replies.value = List<String>.unmodifiable(
        raw.where((String s) => s.trim().isNotEmpty),
      );
    } catch (_) {
      // تخزين مش متاح: القايمة بتفضل فاضية والشيت بيقول «مفيش ردود».
    }
  }

  /// بتضيف رد جديد (المكرر ما بيتضافش مرتين).
  Future<void> add(String text) async {
    final String clean = text.trim();
    if (clean.isEmpty) return;
    if (replies.value.contains(clean)) return;
    final List<String> next = <String>[
      clean.length > maxLength ? clean.substring(0, maxLength) : clean,
      ...replies.value,
    ];
    await _save(next);
  }

  Future<void> remove(String text) async {
    await _save(<String>[
      for (final String reply in replies.value)
        if (reply != text) reply,
    ]);
  }

  /// للاختبارات: بترجع للحالة الفاضية وتخلي `load` تقرا من التخزين تاني.
  @visibleForTesting
  Future<void> resetForTest() async {
    _loaded = false;
    replies.value = const <String>[];
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (_) {
      // مفيش تخزين في التست: الحالة الفاضية كفاية.
    }
  }

  Future<void> _save(List<String> next) async {
    replies.value = List<String>.unmodifiable(next);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(storageKey, next);
    } catch (_) {
      // الحفظ فشل: الرد بيفضل للجلسة دي.
    }
  }
}

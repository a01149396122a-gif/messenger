import 'package:shared_preferences/shared_preferences.dart';

/// ذاكرة التنبيهات: عشان إشعار التحديث يفضل هادي.
///
/// من غيرها التطبيق كان بيفتح كل مرة على نافذة «فيه نسخة أحدث»، وده إزعاج
/// مش تنبيه. القاعدة هنا:
///   - التحديث الاختياري بيتعرض مرة واحدة لكل نسخة، ولو المستخدم قال
///     «بعدين» منرجعش نعرضه قبل ٣ أيام.
///   - التحديث الإجباري بيتعرض كل مرة (ده مش إزعاج، ده شرط تشغيل).
class UpdatePrefs {
  UpdatePrefs({SharedPreferences? prefs, DateTime Function()? now})
      : _prefs = prefs,
        _now = now ?? DateTime.now;

  static const String _kDismissedBuild = 'update.dismissed_build';
  static const String _kDismissedAt = 'update.dismissed_at';
  static const String _kLastCheck = 'update.last_check_at';
  static const String _kPendingBuild = 'update.pending_build';

  /// بعد كده نعيد التنبيه لو المستخدم كان أجّل.
  static const Duration remindAfter = Duration(days: 3);

  /// مش بنسأل السيرفر أكتر من كده في اليوم العادي.
  static const Duration checkInterval = Duration(hours: 6); // design-lint: ok — فاصل فحص التحديث، مش مدة حركة

  final SharedPreferences? _prefs;
  final DateTime Function() _now;

  Future<SharedPreferences> _p() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<void> dismiss(int build) async {
    final prefs = await _p();
    await prefs.setInt(_kDismissedBuild, build);
    await prefs.setInt(_kDismissedAt, _now().millisecondsSinceEpoch);
  }

  Future<void> markChecked() async {
    final prefs = await _p();
    await prefs.setInt(_kLastCheck, _now().millisecondsSinceEpoch);
  }

  Future<DateTime?> lastCheck() async {
    final prefs = await _p();
    final ms = prefs.getInt(_kLastCheck);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// هل الفحص بقى مستحق؟ (بنسأل السيرفر كل ٦ ساعات بالكتير).
  Future<bool> shouldCheck() async {
    final last = await lastCheck();
    if (last == null) return true;
    return _now().difference(last) >= checkInterval;
  }

  /// هل نعرض تنبيه النسخة [build]؟
  Future<bool> shouldShow(int build) async {
    final prefs = await _p();
    if (prefs.getInt(_kDismissedBuild) != build) return true;
    final at = prefs.getInt(_kDismissedAt);
    if (at == null) return true;
    final dismissedAt = DateTime.fromMillisecondsSinceEpoch(at);
    return _now().difference(dismissedAt) >= remindAfter;
  }

  /// النسخة اللي المستخدم بدأ ينزّلها (عشان نكملها لو رجع للتطبيق).
  Future<void> setPending(int build) async {
    final prefs = await _p();
    await prefs.setInt(_kPendingBuild, build);
  }

  Future<int?> pending() async {
    final prefs = await _p();
    return prefs.getInt(_kPendingBuild);
  }

  Future<void> clearPending() async {
    final prefs = await _p();
    await prefs.remove(_kPendingBuild);
  }
}

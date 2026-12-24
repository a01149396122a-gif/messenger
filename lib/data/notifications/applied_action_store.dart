import 'package:shared_preferences/shared_preferences.dart';

/// سجل الأفعال اللي اتنفّذت فعلًا من إشعار.
///
/// ليه مش كفاية إن الفعل يتأكّد (ack) في الطابور: التأكيد بيحصل **بعد**
/// التنفيذ، ولو التطبيق اتقتل بين التنفيذ والتأكيد، الفعل بيرجع في أول drain
/// جاي. لو ده رد، معناه رسالة بتتبعت مرتين. السجل ده بيقول «الفعل ده
/// اتنفّذ» قبل التأكيد، فالإعادة بتأكّد بس من غير تنفيذ.
abstract interface class AppliedActionStore {
  Future<bool> hasApplied(String actionId);
  Future<void> markApplied(String actionId);
}

/// التخزين على `SharedPreferences` (نفس تخزين التطبيق اللي بيفضل بعد القفل).
class PrefsAppliedActionStore implements AppliedActionStore {
  PrefsAppliedActionStore({SharedPreferences? prefs}) : _prefs = prefs;

  final SharedPreferences? _prefs;

  static const String key = 'rasayel_applied_notif_actions';

  /// آخر ٢٠٠ فعل بس: أقدم من كده مستحيل يكون لسه في الطابور (الطابور نفسه
  /// مسقوف بـ٥٠)، فحفظه للأبد مجرد ملف بيكبر.
  static const int maxEntries = 200;

  Future<SharedPreferences> _store() async =>
      _prefs ?? await SharedPreferences.getInstance();

  @override
  Future<bool> hasApplied(String actionId) async {
    if (actionId.isEmpty) return false;
    final SharedPreferences prefs = await _store();
    return (prefs.getStringList(key) ?? const <String>[]).contains(actionId);
  }

  @override
  Future<void> markApplied(String actionId) async {
    if (actionId.isEmpty) return;
    final SharedPreferences prefs = await _store();
    final List<String> current =
        prefs.getStringList(key) ?? const <String>[];
    if (current.contains(actionId)) return;
    final List<String> next = <String>[...current, actionId];
    final List<String> capped = next.length > maxEntries
        ? next.sublist(next.length - maxEntries)
        : next;
    if (!await prefs.setStringList(key, capped)) {
      await prefs.reload();
      throw StateError('Could not persist notification action');
    }
  }
}

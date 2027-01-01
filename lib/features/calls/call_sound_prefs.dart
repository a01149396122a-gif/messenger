import 'package:shared_preferences/shared_preferences.dart';

/// نغمة رنين المكالمة: النغمة اللي في التطبيق أو صامت.
///
/// قرار المالك: مدخلين بس دلوقتي — `assets/sounds/ring.wav` و«صامت» — من
/// غير ملفات جديدة ولا بلجن نظام. أي نغمة تانية بتبقى قرار لوحده.
enum CallRingtone { ring, silent }

class CallSoundPrefs {
  CallSoundPrefs({SharedPreferences? prefs}) : _prefs = prefs;

  static final CallSoundPrefs instance = CallSoundPrefs();

  static const String storageKey = 'calls.ringtone.v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<CallRingtone> load() async {
    final prefs = await _store;
    return prefs.getString(storageKey) == 'silent'
        ? CallRingtone.silent
        : CallRingtone.ring;
  }

  Future<void> save(CallRingtone value) async {
    final prefs = await _store;
    await prefs.setString(
        storageKey, value == CallRingtone.silent ? 'silent' : 'ring');
  }
}

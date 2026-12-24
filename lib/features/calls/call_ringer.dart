import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../../core/haptics/app_haptics.dart';
import '../../core/settings/app_settings_store.dart';
import 'call_sound_prefs.dart';

/// نغمة الرنين والاهتزاز وقت الرنين.
///
/// ليه مش CallKit؟ لأن CallKit مخصص لأندرويد/iOS. على الويب (وأي منصة مش
/// مدعومة) البلجن بيرمي MissingPluginException، فالمكالمة كانت بترن في
/// صمت. الملف ده بيغطي الحالتين: نغمة من أصل في التطبيق + اهتزاز خفيف.
class CallRinger {
  CallRinger._();

  static final CallRinger instance = CallRinger._();

  AudioPlayer? _player;
  Timer? _haptics;
  bool _starting = false;

  bool get isRinging => _player != null || _haptics != null;

  /// [outgoing] بيرن بنغمة أهدى (المستخدم شايف الشاشة أصلًا).
  Future<void> start({bool outgoing = false}) async {
    if (_starting || isRinging) return;
    _starting = true;
    // «صامت» في إعدادات نغمة الرنين: بنكمّل الاهتزاز بس من غير صوت.
    final ringtone = await CallSoundPrefs.instance.load();
    try {
      if (ringtone == CallRingtone.silent) return;
      final player = AudioPlayer();
      await player.setAsset('assets/sounds/ring.wav');
      await player.setLoopMode(LoopMode.one);
      await player.setVolume(outgoing ? 0.55 : 1.0);
      unawaited(player.play());
      _player = player;
    } catch (error) {
      // الصوت مش حرج: الاهتزاز والشاشة بيكفوا
      debugPrint('ringtone failed: $error');
    } finally {
      _starting = false;
    }
    _haptics?.cancel();
    // الاهتزاز على الموبايل بس: الويب مش بيدعمه بشكل موثوق.
    if (kIsWeb) return;
    // المستخدم قافل الاهتزاز من إعدادات المكالمات: صوت بس.
    if (!vibrationAllowed()) return;
    _haptics = Timer.periodic(const Duration(milliseconds: 1500), (_) { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      AppHaptics.trigger(AppHaptic.heavy);
    });
  }

  /// هل الاهتزاز مسموح؟ (مفتاح «اهتزاز عند الرنين» في إعدادات المكالمات)
  @visibleForTesting
  static bool vibrationAllowed() =>
      AppSettingsStore.instance.callVibrate.value;

  Future<void> stop() async {
    _haptics?.cancel();
    _haptics = null;
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.stop();
      await player.dispose();
    } catch (_) {
      // اللاعب بيتقفل مع الصفحة لو فشل
    }
  }
}

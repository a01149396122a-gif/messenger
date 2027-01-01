import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../../core/haptics/app_haptics.dart';
import '../../core/settings/app_settings_store.dart';
import '../../core/settings/notification_alerts.dart';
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

  /// رقم الجيل: بيتزوّد مع كل [stop].
  ///
  /// تحميل النغمة بياخد وقت (قراءة الإعداد + تحميل الأصل + تجهيز اللاعب)،
  /// ولو المكالمة خلصت في النص كان [start] بيكمّل ويشغّل الصوت بعد ما
  /// الرنين اتقفل — النغمة تفضل شغالة بعد نهاية المكالمة. كل خطوة بعد
  /// `await` بتتأكد إن الجيل ما اتغيّرش.
  int _generation = 0;

  bool get isRinging => _player != null || _haptics != null;

  /// [outgoing] بيرن بنغمة أهدى (المستخدم شايف الشاشة أصلًا).
  Future<void> start({bool outgoing = false}) async {
    if (_starting || isRinging) return;
    // شكل تنبيه «المكالمات» من صفحة الإشعارات بيحكم على المكالمة الواردة:
    // «صامت» و«باهت» معناهم إن المكالمة توصل الدرج بس — من غير نغمة ولا
    // اهتزاز. قبل الربط ده كان الصف بيتحفظ وبيتعرض، والرنّال مش شايفه،
    // فالمستخدم يظبط المكالمات على صامت والتليفون يفضل يرن.
    //
    // المكالمة الصادرة مش إشعار: نغمة الانتظار رد فعل على دوسة المستخدم
    // نفسه، فإعداد شكل الإشعار مش بيخصها.
    final NotificationAlert callAlert =
        NotificationAlertStore.instance.valueOf(NotificationKind.call);
    final bool alertPlaysSound = outgoing || callAlert.playsSound;
    final bool alertVibrates = outgoing || callAlert.vibrates;
    _starting = true;
    final int generation = _generation;
    // «صامت» في إعدادات نغمة الرنين: بنكمّل الاهتزاز بس من غير صوت.
    final ringtone = await CallSoundPrefs.instance.load();
    try {
      // المكالمة اتقفلت وإحنا بنقرا الإعداد: مفيش رنين يتسلّح.
      if (generation != _generation) return;
      // «صامت» بيقفل الصوت بس، مش الرنين كله: الاهتزاز تحت بيكمل.
      // وشكل الإشعار «صامت»/«باهت» بيقفل الصوت كمان.
      if (alertPlaysSound && ringtone != CallRingtone.silent) {
        final player = AudioPlayer();
        await player.setAsset('assets/sounds/ring.wav');
        await player.setLoopMode(LoopMode.one);
        await player.setVolume(outgoing ? 0.55 : 1.0);
        // [stop] اتنادى والنغمة لسه بتتحمّل: اللاعب الجديد بيتقفل مكانه
        // ومفيش صوت بيبدأ.
        if (generation != _generation) {
          unawaited(player.dispose());
          return;
        }
        unawaited(player.play());
        _player = player;
      }
    } catch (error) {
      // الصوت مش حرج: الاهتزاز والشاشة بيكفوا
      debugPrint('ringtone failed: $error');
    } finally {
      _starting = false;
    }
    if (generation != _generation) return;
    _haptics?.cancel();
    // الاهتزاز على الموبايل بس: الويب مش بيدعمه بشكل موثوق.
    if (kIsWeb) return;
    // شكل الإشعار «صامت»: مفيش اهتزاز كمان — مش صوت بس.
    if (!alertVibrates) return;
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
    // جيل جديد: أي [start] لسه بيتحمّل بيسيب الشغل بدل ما يشغّل نغمة
    // لمكالمة خلصت.
    _generation++;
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

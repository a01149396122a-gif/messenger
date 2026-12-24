import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../settings/settings_widgets.dart';
import 'call_sound_prefs.dart';

/// نغمة رنين المكالمات: مدخلين بس — النغمة اللي في التطبيق و«صامت».
///
/// قرار المالك: مفيش ملفات صوت جديدة ولا بلجن نغمات نظام في الجولة دي.
class CallRingtoneScreen extends StatefulWidget {
  const CallRingtoneScreen({super.key, this.prefs});

  final CallSoundPrefs? prefs;

  @override
  State<CallRingtoneScreen> createState() => _CallRingtoneScreenState();
}

class _CallRingtoneScreenState extends State<CallRingtoneScreen> {
  late final CallSoundPrefs _prefs = widget.prefs ?? CallSoundPrefs.instance;
  CallRingtone? _value;
  AudioPlayer? _preview;
  bool _previewing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final value = await _prefs.load();
    if (!mounted) return;
    setState(() => _value = value);
  }

  Future<void> _pick(CallRingtone value) async {
    setState(() => _value = value);
    await _prefs.save(value);
    // معاينة فورية: الاختيار لازم يتسمع، وإلا المستخدم مش عارف هو اختار إيه.
    if (value == CallRingtone.silent) {
      await _stopPreview();
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('المكالمة هترن من غير صوت'),
        ));
      }
    } else {
      await _playPreview();
    }
  }

  /// بيشغّل النغمة ٤ ثواني وبعدها بيقف لوحده.
  Future<void> _playPreview() async {
    await _stopPreview();
    final player = AudioPlayer();
    _preview = player;
    try {
      await player.setAsset('assets/sounds/ring.wav');
      await player.setVolume(0.8);
      if (!mounted) return;
      setState(() => _previewing = true);
      unawaited(player.play());
      await Future<void>.delayed(const Duration(seconds: 4)); // design-lint: ok (مدة معاينة، مش حركة)
    } catch (_) {
      // الصوت مش حرج: الاختيار اتحفظ على أي حال.
    } finally {
      if (mounted) setState(() => _previewing = false);
      await _stopPreview();
    }
  }

  Future<void> _stopPreview() async {
    final player = _preview;
    _preview = null;
    if (player == null) return;
    try {
      await player.stop();
      await player.dispose();
    } catch (_) {
      // مفيش حاجة تتعمل لو الفتح اتقفل في النص.
    }
  }

  @override
  void dispose() {
    unawaited(_stopPreview());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar('نغمة الرنين'),
      body: DesktopSettingsBody(
        child: value == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: <Widget>[
                  RadioListTile<CallRingtone>(
                    value: CallRingtone.ring,
                    groupValue: value,
                    onChanged: (CallRingtone? v) =>
                        v == null ? null : _pick(v),
                    title: const Text('نغمة رسايل'),
                    subtitle: Text(_previewing
                        ? 'بتتشغّل دلوقتي…'
                        : 'اضغط تسمعها قبل ما تختار'),
                  ),
                  RadioListTile<CallRingtone>(
                    value: CallRingtone.silent,
                    groupValue: value,
                    onChanged: (CallRingtone? v) =>
                        v == null ? null : _pick(v),
                    title: const Text('صامت'),
                    subtitle: const Text('المكالمة بترن من غير صوت'),
                  ),
                ],
              ),
      ),
    );
  }
}

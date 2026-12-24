import 'dart:async';

import 'package:flutter/material.dart';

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
                    subtitle: const Text('assets/sounds/ring.wav'),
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
